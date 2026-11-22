//
//  BBParser.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 10.03.2025.
//

import UIKit // TODO: Remove after UIFont removal
import Models

public struct BBAttributedParser {
    
    public static func parse(text: AttributedString, attachments: [Attachment]) -> [BBContainerNode] {
        var parser = BBAttributedParser(text: text, attachments: attachments)
        return parser.parse()
    }
    
    private var attributedTokenizer: BBAttributedTokenizer
    private let attachments: [Attachment]
    private var usedAttachmentIDs: Set<Int> = []
    private var openingTags: [(tag: BBTag, attribute: NSAttributedString?)] = []
    
    private init(text: AttributedString, attachments: [Attachment]) {
        attributedTokenizer = BBAttributedTokenizer(string: text)
        self.attachments = attachments
    }
    
    private mutating func parse() -> [BBContainerNode] {
        var elements: [BBContainerNode] = []
        
        while let token = attributedTokenizer.nextToken() {
            // print("ATTRIBUTED TOKEN: \(token)")
            if let tag = token.tag, !tag.isContainerTag {
                elements.append(.text(token.description))
                continue
            }
            
            switch token {
            case let .openingTag(tag, attribute):
                if tag == .attachment {
                    if let attribute, let attachment = resolveAttachment(attribute.string) {
                        elements.append(.attachment(attachment))
                    } else {
                        elements.append(.text(token.description))
                    }
                    continue
                }
                if tag == .smile {
                    // Смайл не имеет закрывающего тега, так что сразу добавляем напрямую
                    elements.append(.smile(attribute!))
                    continue
                }
                openingTags.append((tag, attribute))
                elements.append(contentsOf: parse())
                
            case let .closingTag(tag) where openingTags.contains(where: { $0.tag == tag }):
                let attribute = openingTags.last(where: { $0.tag == tag })?.attribute
                guard let containerNode = close(tag, attribute: attribute, elements: elements) else {
                    fatalError("Не найдена открывающая пара")
                }
                return [containerNode]
                
            case let .text(text):
                elements.append(.text(text))
                
            default: // E.g. закрывающий тег у которого нет пары
                elements.append(.text(token.description))
            }
        }
        
        // TODO: Inject attributes instead of Import?
        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.defaultBBFont,
            .foregroundColor: UIColor(resource: .Labels.primary)
        ]
        
        let textElements: [BBContainerNode] = openingTags.map {
            .text(NSAttributedString(string: "[" + $0.tag.rawValue + "]", attributes: attributes))
        }
        elements.insert(contentsOf: textElements, at: 0)
        openingTags.removeAll()
        
        // Adding attachments spoiler for all attachments that weren't used in post
        let imageNodes = attachments
            .filter { $0.type == .image && !usedAttachmentIDs.contains($0.id) }
            .map { BBContainerNode.attachment(NSAttributedString(string: "\"\($0.id):\($0.name)\"")) }
        if !imageNodes.isEmpty {
            elements.append(.spoiler(NSAttributedString(string: "Прикрепленные изображения", attributes: attributes), imageNodes))
        }
        
        attributes[.font] = UIFont.preferredFont(forBBCodeSize: 2).boldFont()
        
        // Adding files block for all attachments that weren't used in post
        let fileNodes = attachments
            .filter { $0.type == .file && !usedAttachmentIDs.contains($0.id) }
            .map { BBContainerNode.attachment(NSAttributedString(string: "\"\($0.id):\($0.name)\""))}
        if !fileNodes.isEmpty {
            elements.append(.text(NSAttributedString(string: "\n\nПрикрепленные файлы\n", attributes: attributes)))
            for (index, fileNode) in fileNodes.enumerated() {
                if index != 0 { elements.append(.text(NSAttributedString(string: " "))) }
                elements.append(fileNode)
            }
        }
        
        return elements
    }

    private mutating func resolveAttachment(_ attribute: String) -> NSAttributedString? {
        let payload = attribute.first == "\"" && attribute.last == "\""
            ? attribute.dropFirst().dropLast()
            : attribute[...]
        let parts = payload.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard let rawID = parts.first,
              let id = Int(rawID),
              let attachment = attachments.first(where: { $0.id == id }) else {
            return nil
        }

        usedAttachmentIDs.insert(id)
        let filename = parts.count == 2 && !parts[1].isEmpty ? String(parts[1]) : attachment.name
        // BBBuilder and TopicBuilder consume attachment attributes in the quoted ID:filename format
        return NSAttributedString(string: "\"\(id):\(filename)\"")
    }
    
    private mutating func close(_ tag: BBTag, attribute: NSAttributedString?, elements: [BBContainerNode]) -> BBContainerNode? {
        var newElements = elements
        
        while openingTags.count > 0 {
            // TODO: Апдейтнуть до BBParser варианта?
            let openingTag = openingTags.popLast()!
            if openingTag.tag == tag {
                break
            } else {
                newElements.insert(.text(NSAttributedString(string: tag.rawValue)), at: 0)
            }
        }
        
        return BBContainerNode(tag: tag, attribute: attribute, children: newElements)
    }
}

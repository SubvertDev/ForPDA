//
//  BBBuilderTests.swift
//  ForPDATests
//
//  Created by Ilia Lubianoi on 12.03.2025.
//

import Testing
import UIKit
import Models
@testable import SharedUI
@testable import BBBuilder
import CustomDump

struct BBBuilderTests {

    @Test func idOnlyFileAttachmentUsesMetadataFilename() throws {
        let nodes = BBBuilder.build(
            text: "[attachment=\"123\"]",
            attachments: [.file(id: 123, name: "example.zip")]
        )
        guard case let .text(text) = try #require(nodes.first) else {
            Issue.record("Expected a file attachment rendered as text")
            return
        }

        expectNoDifference(nodes.count, 1)
        expectNoDifference(text.string, "\u{FFFC}example.zip (0 Б)")
        try #require(text.length > 0)
        let downloadURL = text.attribute(.link, at: 0, effectiveRange: nil) as? URL
        expectNoDifference(downloadURL?.absoluteString, "https://4pda.to/forum/dl/post/123/example.zip")
    }

    @Test func idOnlyImageAttachmentRendersOutsideTheAttachmentsSpoiler() {
        let nodes = BBBuilder.build(
            text: "[attachment=\"456\"]",
            attachments: [.image(id: 456)]
        )

        expectNoDifference(nodes, [.attachment(NSAttributedString(string: "\"456:name.jpg\""))])
    }

    @Test(arguments: ["[attachment=\"789\"]", "[attachment=\"invalid:file.zip\"]", "[attachment]"])
    func unresolvedOrMalformedAttachmentRemainsText(tag: String) {
        let nodes = BBBuilder.build(text: tag)

        expectNoDifference(nodes, [.text(tag.withAttributes(BBRenderer.defaultAttributes))])
    }
    
    // MARK: - Texts

    @Test func singleText() async throws {
        let text = "test"
        let nodes = BBBuilder.build(text: text)
        #expect(nodes == [.text(text.withAttributes(BBRenderer.defaultAttributes))])
    }
    
    @Test func singleTextWithNewlinesTrimmedFromBothSides() async throws {
        let text = "\ntest\n"
        let nodes = BBBuilder.build(text: text)
        let expectedText = text.trimmingCharacters(in: .newlines)
        #expect(nodes == [.text(expectedText.withAttributes(BBRenderer.defaultAttributes))])
    }
    
    @Test func singleTextBeforeNonTextIsTrimmedLeadingOnly() async throws {
        let text = "\ntest[spoiler][/spoiler]"
        let nodes = BBBuilder.build(text: text)
        let expectedText = "test"
        #expect(nodes == [
            .text(expectedText.withAttributes(BBRenderer.defaultAttributes)),
            .spoiler(nil, [])
        ])
    }
    
    @Test func singleTextAfterNonTextIsTrimmedBothSides() async throws {
        let text = "[spoiler][/spoiler]\ntest\n"
        let nodes = BBBuilder.build(text: text)
        let expectedText = "test"
        #expect(nodes == [
            .spoiler(nil, []),
            .text(expectedText.withAttributes(BBRenderer.defaultAttributes))
        ])
    }
    
    @Test func singleTextBeforeFileAttachmentIsNotTrimmedTrailing() async throws {
        let id = 0
        let prefixTextWithTrailingNewline = "text\n"
        let text = prefixTextWithTrailingNewline + String.fileAttachment(id: id)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(text.string.prefix(prefixTextWithTrailingNewline.count) == prefixTextWithTrailingNewline)
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func singleTextBeforeImageAttachmentIsNotTrimmedTrailing() async throws {
        let id = 0
        let prefixTextWithTrailingNewline = "text\n\n"
        let text = prefixTextWithTrailingNewline + String.imageAttachment(id: id)
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(text.string.prefix(prefixTextWithTrailingNewline.count) == prefixTextWithTrailingNewline)
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func singleTextAfterSpoilerIsTrimmedLeading() async throws {
        let text = "[quote]quote[/quote] test"
        let nodes = BBBuilder.build(text: text)
        if case let .text(text) = nodes[1], nodes.count == 2 {
            #expect(text.string.prefix(1) != " ")
        } else {
            Issue.record("Expected node is not text or nodes count is wrong")
        }
    }

    @Test func htmlEntityIsNotDecodedInsideCodeBlock() async throws {
        let text = "[code]&#128512;[/code]"
        let nodes = BBBuilder.build(text: text)
        if case let .code(_, codeNodes) = nodes.first,
           case let .text(codeText) = codeNodes.first {
            #expect(codeText.string == "&#128512;")
        } else {
            Issue.record("Expected first node to be code with text")
        }
    }

    @Test func codeBlockPreservesLiteralTagsAndStopsAtClosingTag() throws {
        let body = "[img]// example.com/image.png[/img]\n[b]Inside[/b]"
        let nodes = BBBuilder.build(text: "[code]\(body)[/CODE][b]Outside[/b]")

        guard case let .code(_, children) = nodes.first,
              case let .text(code) = children.first,
              case let .text(after) = nodes.last else {
            Issue.record("Expected a code block followed by formatted text")
            return
        }
        #expect(children.count == 1)
        #expect(code.string == body)
        #expect(after.string == "Outside")
    }

    @Test func smileIsNotConvertedInsideCodeBlock() async throws {
        let text = "[code]:)[/code]"
        let nodes = BBBuilder.build(text: text)
        if case let .code(_, codeNodes) = nodes.first,
           case let .text(codeText) = codeNodes.first {
            #expect(codeText.string == ":)")
        } else {
            Issue.record("Expected first node to be code with text")
        }
    }
    
    @Test func tokenizer() async throws {
        let text = "[attachment=\"1234567:1.png"
        let nodes = BBBuilder.build(text: text)
        if case let .text(innerText) = nodes.first {
            #expect(innerText.string == text)
        } else {
            Issue.record("Expected node is not text or nodes count is wrong")
        }
    }
    
    // MARK: - Lists
    
    @Test func missedNewlinesAreHandledInList() async throws {
        let text = "[list][*]test1[*]test2[/list]"
        let nodes = BBBuilder.build(text: text, attachments: [])
        #expect(nodes == [
            .list(.bullet, [
                .text("• test1\n• test2".withAttributes(BBRenderer.defaultAttributes))
            ])
        ])
    }
    
    // MARK: - Image Attachments

    @Test(arguments: [
        ("Format:PNG or JPEG", "Format:PNG or JPEG"),
        ("Thanks :D!", "Thanks :D!"),
        ("Works :D and :happy: too", "Works \u{FFFC} and \u{FFFC} too"),
        ("Great:happy:news!", "Great\u{FFFC}news!"),
        ("Thanks!:happy::dancer:!", "Thanks!\u{FFFC}\u{FFFC}!"),
        ("First line\n:-) Next line", "First line\n\u{FFFC} Next line"),
        (":D Great news", "\u{FFFC} Great news"),
        ("Great news :D", "Great news \u{FFFC}")
    ])
    func smileRenderingRespectsCodeBoundaries(source: String, expected: String) throws {
        let node = try #require(BBBuilder.build(text: source).first)
        guard case let .text(text) = node else {
            Issue.record("Expected a text node")
            return
        }
        #expect(text.string == expected)
    }

    @Test func onlyAnimatedSmileWithAliasUsesHDFilename() throws {
        let animated = try #require(BBSmile.list.first { $0.code == ":-D" })
        let still = BBSmile(":still:", "st_biggrin_000", 18, 18, "biggrin")
        let withoutAlias = try #require(BBSmile.list.first { $0.code == ":laugh:" })
        #expect(animated.animationURL?.absoluteString == "https://s.4pda.to/img/emot_hd/biggrin.png")
        #expect(still.animationURL == nil)
        #expect(withoutAlias.animationURL == nil)
    }

    @Test(arguments: [":D", ":-D", ";-)", ":dancer:"])
    func animatedSmileKeepsItsBundledPosterInTheAnimatedSlot(code: String) throws {
        let expectedSizes = [
            ":D": CGSize(width: 18, height: 19),
            ":-D": CGSize(width: 18, height: 19),
            ";-)": CGSize(width: 18, height: 18),
            ":dancer:": CGSize(width: 35, height: 22)
        ]
        let nodes = BBBuilder.build(text: code)
        guard case let .text(text) = try #require(nodes.first) else {
            Issue.record("Expected an inline smile")
            return
        }

        #expect(text.string == "\u{FFFC}")
        let attachment = try #require(text.attribute(.attachment, at: 0, effectiveRange: nil) as? SmileAttachment)
        #expect(attachment.image != nil)
        #expect(attachment.displaySize == expectedSizes[code])
    }

    @MainActor
    @Test(arguments: [":happy:", ":dancer:"])
    func smileAlignsWithTheSurroundingTextBaseline(code: String) throws {
        let nodes = BBBuilder.build(text: "x \(code)")
        guard case let .text(text) = try #require(nodes.first) else {
            Issue.record("Expected a text node")
            return
        }

        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 200, height: 200))
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        let smileRange = NSRange(location: 2, length: 1)
        try #require(storage.length >= NSMaxRange(smileRange))
        try #require(storage.attribute(.attachment, at: smileRange.location, effectiveRange: nil) is AsyncTextAttachment)

        manager.ensureLayout(for: container)
        let smileGlyph = manager.glyphRange(forCharacterRange: smileRange, actualCharacterRange: nil)
        let smileBaseline = manager.location(forGlyphAt: smileGlyph.location).y
        let textBaseline = manager.location(forGlyphAt: 0).y
        #expect(abs(smileBaseline - textBaseline) < 0.01)
    }

    @MainActor
    @Test func copyingSelectionRecoversAnimatedAndStaticSmileCodes() throws {
        let nodes = BBBuilder.build(text: "Before :D :happy: after")
        guard case let .text(text) = try #require(nodes.first) else {
            Issue.record("Expected a text node")
            return
        }

        let range = (text.string as NSString).range(of: "\u{FFFC} \u{FFFC}")
        let selection = CopyableRichTextView.selectionWithAttachmentText(in: text, range: range)
        #expect(selection?.string == ":D :happy:")
    }

    @Test func imageInsideUrlUsesUrlAsAttachmentLink() async throws {
        let link = try #require(URL(string: "https://4pda.to/forum/index.php?showforum=281"))
        let imageUrl = try #require(URL(string: "https://4pda.to/static/forum/style_images/f/281-i.png"))
        let nodes = BBBuilder.build(
            text: "[url=\"\(link.absoluteString)\"][img]\(imageUrl.absoluteString)[/img][/url]"
        )

        guard case let .text(text) = nodes.first,
              nodes.count == 1,
              let attachment = text.attribute(.attachment, at: 0, effectiveRange: nil) as? AsyncTextAttachment
        else {
            Issue.record("Expected a single text node containing an async image attachment")
            return
        }

        #expect(attachment.attachmentUrl == imageUrl)
        #expect(attachment.link == link)
    }
    
    @Test func singleImageAttachment() async throws {
        let id = 0
        let text = String.imageAttachment(id: id)
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        let imageAttachmentAttribute = "\"\(Attachment.image(id: id).id):\(Attachment.image(id: 0).name)\""
        #expect(nodes == [.attachment(imageAttachmentAttribute.asAttributed())])
    }
    
    @Test func doubleImageAttachments() async throws {
        let firstId = 0
        let secondId = 1
        let text = String.imageAttachment(id: firstId) + String.imageAttachment(id: secondId)
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: firstId), .image(id: secondId)])
        let firstImageAttachmentAttribute = "\"\(Attachment.image(id: firstId).id):\(Attachment.image(id: firstId).name)\""
        let secondImageAttachmentAttribute = "\"\(Attachment.image(id: secondId).id):\(Attachment.image(id: secondId).name)\""
        #expect(nodes == [
            .attachment(firstImageAttachmentAttribute.asAttributed()),
            .attachment(secondImageAttachmentAttribute.asAttributed())
        ])
    }
    
    @Test func doubleImageAttachmentsSeparatedBySpace() async throws {
        let firstId = 0
        let secondId = 1
        let text = String.imageAttachment(id: firstId) + " " + String.imageAttachment(id: secondId)
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: firstId), .image(id: secondId)])
        let firstImageAttachmentAttribute = "\"\(Attachment.image(id: firstId).id):\(Attachment.image(id: firstId).name)\""
        let secondImageAttachmentAttribute = "\"\(Attachment.image(id: secondId).id):\(Attachment.image(id: secondId).name)\""
        #expect(nodes == [
            .attachment(firstImageAttachmentAttribute.asAttributed()),
            .attachment(secondImageAttachmentAttribute.asAttributed())
        ])
    }
    
    @Test func inlineImageAttachment() async throws {
        let id = 0
        let text = "inline" + String.imageAttachment(id: id) + "attachment"
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        if case let .text(text) = nodes.first {
            #expect(nodes == [.text(text)])
        } else {
            Issue.record("Node is not text")
        }
    }
    
    @Test func inlineImageAttachmentBeforeTextIsTrimmed() async throws {
        let id = 0
        let text = String.imageAttachment(id: id) + "test"
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(!text.string.contains("\n"))
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func imageAttachmentBeforeNewlineTextIsNotInlineAndTextIsTrimmedLeading() async throws {
        let id = 0
        let text = String.imageAttachment(id: id) + "\nText"
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        #expect(nodes == [
            .attachment(.imageAttachmentAttribute(id: id)),
            .text("Text".withAttributes(BBRenderer.defaultAttributes))
        ])
    }
    
    @Test func imageAttachmentAfterNewlineInsideSpoiler() async throws {
        let id = 0
        let text = "[spoiler]\n\n" + String.imageAttachment(id: id) + "[/spoiler]"
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        if case let .spoiler(spoilerAttributes, spoilerNodes) = nodes.first {
            if case .attachment = spoilerNodes.first {
                #expect(nodes == [
                    .spoiler(spoilerAttributes, [
                        .attachment(.imageAttachmentAttribute(id: 0))
                    ])
                ])
            } else {
                Issue.record("First inner node is not attachment")
            }
        } else {
            Issue.record("First outer node is not spoiler")
        }
    }
    
    @Test func imageAttachmentAfterNewline() async throws {
        let id = 0
        let text = "Test\n" + String.imageAttachment(id: id) + "\n\n"
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(nodes == [.text(text)])
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func imageAttachmentAfterWhitespaceWithInlineImageAttachmentBefore() async throws {
        let firstId = 0
        let secondId = 1
        let text = "Test\n\n" + String.imageAttachment(id: firstId) + " " + String.imageAttachment(id: secondId)
        let nodes = BBBuilder.build(text: text, attachments: [.image(id: firstId), .image(id: secondId)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(nodes == [.text(text)])
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func noAttachmentIsConvertedToText() async throws {
        let id = 0
        let text = String.imageAttachment(id: id)
        let nodes = BBBuilder.build(text: text)
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(nodes == [.text(text)])
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    // MARK: - File Attachments
    
    @Test func fileAttachmentAfterText() async throws {
        let id = 0
        let text = "Test" + String.fileAttachment(id: id)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(nodes == [.text(text)])
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentAfterTextWithNewlineNotTrimmed() async throws {
        let id = 0
        let prefixTextWithNewline = "Test\n"
        let text = prefixTextWithNewline + String.fileAttachment(id: id)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            // #expect(nodes == [.text(text)]) // Too cumbersome to do right
            #expect(text.string.prefix(prefixTextWithNewline.count) == prefixTextWithNewline)
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentsWithoutNewlineAreNewlined() async throws {
        let firstId = 0
        let secondId = 1
        let text = String.fileAttachment(id: firstId) + String.fileAttachment(id: secondId)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: firstId), .file(id: secondId)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(text.string.contains("\n"))
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentAddsNewlineForTextAfter() async throws {
        let file = File(id: 0, name: "name.zip", size: 0, downloads: nil)
        let text = String.fileAttachment(id: file.id) + "text"
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: file.id)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(text.string == fileConstructor(file) + "\ntext")
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentTreatsWhitespaceBeforeOtherAttachmentAsNewline() async throws {
        let file1 = File(id: 1, name: "name1.zip", size: 0, downloads: nil)
        let file2 = File(id: 2, name: "name2.zip", size: 0, downloads: nil)
        let text = String.fileAttachment(id: file1.id) + " " + String.fileAttachment(id: file2.id)
        let nodes = BBBuilder.build(
            text: text,
            attachments: [
                .file(id: file1.id, name: file1.name, downloads: file1.downloads),
                .file(id: file2.id, name: file2.name, downloads: file2.downloads),
            ]
        )
        if case let .text(text) = nodes.first, nodes.count == 1 {
            #expect(text.string == fileConstructor(file1) + "\n" + fileConstructor(file2))
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentDoesNotAddNewlineForTextBefore() async throws {
        let file = File(id: 0, name: "name.zip", size: 0, downloads: 12)
        let text = "Text: " + String.fileAttachment(id: file.id)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: file.id, downloads: file.downloads)])
        if case let .text(text) = nodes.first, nodes.count == 1 {
            let prefix = "Text: " + fileConstructor(file)
            let expected = [prefix + " Downloads: 12", prefix + " Скачиваний: 12"]
            #expect(expected.contains(text.string))
        } else {
            Issue.record("First node is not text or there's more nodes")
        }
    }
    
    @Test func fileAttachmentDoesNotOverrideSpoilerBefore() async throws {
        let file = File(id: 0, name: "name.zip", size: 0, downloads: nil)
        let text = "[spoiler=screenshots]some text inside[/spoiler]\n" + String.fileAttachment(id: file.id)
        let nodes = BBBuilder.build(text: text, attachments: [.file(id: file.id)])
        guard case .spoiler = nodes.first else {
            Issue.record("First node is not spoiler")
            return
        }
        if case let .text(text) = nodes.last, nodes.count == 2 {
            #expect(text.string == fileConstructor(file))
        } else {
            Issue.record("Non text node or unexpected amount of nodes")
        }
    }
}

// MARK: - Helpers

private struct File {
    let id: Int
    let name: String
    let size: Int
    let downloads: Int?
}

private func fileConstructor(_ file: File) -> String {
    "\u{FFFC}\(file.name) (\(file.size) Б)"
}

private extension Models.Attachment {
    static func image(id: Int) -> Models.Attachment {
        return Attachment(
            id: id, type: .image, name: "name.jpg", size: 0,
            metadata: Attachment.Metadata(
                width: 32, height: 32, url: URL(string: "https://4pda.to/s/Zy0hEHci0VoolKcVH289BigH8f5BA5xRz0kvtrjCPBWYZz2rtz1.png")!
            ),
            downloadCount: nil
        )
    }
    
    static func file(id: Int, name: String = "name.zip", size: Int = 0, downloads: Int? = nil) -> Models.Attachment {
        return Attachment(id: id, type: .file, name: name, size: size, metadata: nil, downloadCount: downloads)
    }
}

private extension String {
    static func imageAttachment(id: Int) -> String {
        return "[attachment=\"\(Attachment.image(id: id).id):\(Attachment.image(id: id).name)\"]"
    }

    static func fileAttachment(id: Int) -> String {
        return "[attachment=\"\(Attachment.file(id: id).id):\(Attachment.file(id: id).name)\"]"
    }
}

private extension NSAttributedString {
    static func imageAttachmentAttribute(id: Int) -> NSAttributedString {
        return NSAttributedString(string: "\"\(Attachment.image(id: id).id):\(Attachment.image(id: id).name)\"")
    }
    
    static func fileAttachmentAttribute(id: Int) -> NSAttributedString {
        return NSAttributedString(string: "\"\(Attachment.file(id: id).id):\(Attachment.file(id: id).name)\"")
    }
}

private extension String {
    func withAttributes(_ attributes: [NSAttributedString.Key : Any]) -> NSAttributedString {
        return NSAttributedString(string: self, attributes: attributes)
    }
}

private extension String {
    func asAttributed(attributes: [NSAttributedString.Key: Any]? = nil) -> NSAttributedString {
        return NSAttributedString(string: self, attributes: attributes)
    }
}

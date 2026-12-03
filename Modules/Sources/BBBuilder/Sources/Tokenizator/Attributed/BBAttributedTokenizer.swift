import SwiftUI

public struct BBAttributedTokenizer {
    
    // MARK: - Stored Properties
    
    private let original: AttributedString
    private let input: AttributedString.UnicodeScalarView
    private var currentIndex: AttributedString.UnicodeScalarView.Index
    private var codeTagDepth = 0

    private static let smilesByFirstScalar = Dictionary(grouping: BBSmile.list.filter {
        $0.code.hasPrefix(":") || ($0.isAnimated && $0.alias != nil)
    }) { $0.code.unicodeScalars.first! }
    
    // MARK: - Computed Properties
    
    private var currentChar: UnicodeScalar? {
        guard currentIndex < input.endIndex else { return nil }
        return input[currentIndex]
    }
    
    private var previousChar: UnicodeScalar? {
        guard currentIndex > input.startIndex else { return nil }
        let index = input.index(before: currentIndex)
        return input[index]
    }
    
    private var nextChar: UnicodeScalar? {
        guard currentIndex < input.endIndex else { return nil }
        let index = input.index(after: currentIndex)
        guard index < input.endIndex else { return nil }
        return input[index]
    }
    
    // MARK: - Init
    
    public init(string: AttributedString) {
        self.original = string
        self.input = string.unicodeScalars
        self.currentIndex = string.unicodeScalars.startIndex
    }
    
    // MARK: - Implementation
    
    public mutating func nextToken() -> BBAttributedToken? {
        // Проверяем есть ли у нас текущий символ, если нет, то текст кончился
        guard let currentChar else { return nil }
        if currentChar == "[" {
            // Начинаем парсить потенциально открывающий/закрывающий тег
            let parseStartIndex = currentIndex
            advanceIndex()
            
            if currentIndex < input.endIndex, input[currentIndex] == "/" {
                // Закрывающий тег
                advanceIndex()
                let tagStartIndex = currentIndex
                // ]
                while currentIndex < input.endIndex, input[currentIndex] != .closingBracket {
                    advanceIndex()
                }
                
                if currentIndex < input.endIndex {
                    let string = input[tagStartIndex..<currentIndex].toString()
                    let tag = BBTag(rawValue: string)
                    if let tag {
                        advanceIndex()
                        if tag == .code, codeTagDepth > 0 {
                            codeTagDepth -= 1
                        }
                        return .closingTag(tag)
                    } else {
                        advanceIndex()
                        let string = AttributedString(original[parseStartIndex..<currentIndex])
                        return .text(NSAttributedString(string))
                    }
                } else {
                    return recoverAsText(from: parseStartIndex)
                }
            } else {
                // Открывающий тег
                let tagStartIndex = currentIndex
                var tagAttribute: String?
                
                // ] =
                while currentIndex < input.endIndex, input[currentIndex] != .closingBracket, input[currentIndex] != .equal {
                    advanceIndex()
                }
                
                let string = input[tagStartIndex..<currentIndex].toString()
                guard let tag = BBTag(rawValue: string) else {
                    // Если мы встретили открывающий тег который не закрылся до конца сообщения, то advance делать не надо
                    if currentIndex < input.endIndex {
                        advanceIndex()
                    }
                    let string = AttributedString(original[parseStartIndex..<currentIndex])
                    return .text(NSAttributedString(string))
                }
                
                // Ищем ближайший знак равенства "=" или пробела " "
                if currentIndex < input.endIndex, input[currentIndex] == .equal {
                    // Тег с атрибутами e.g. [color=red] или [quote name="Govnuk"]
                    advanceIndex()
                    
                    let attributeStartIndex = currentIndex
                    
                    if tag == .spoiler || tag == .quote {
                        // Атрибут спойлера/цитаты может иметь свои бб коды и должен распарситься дополнительно
                        // Тег заканчивается на первой закрывающей скобки без открывающей пары
                        var tagsBalance = 0
                        while currentIndex < input.endIndex {
                            if input[currentIndex] == .openingBracket {
                                tagsBalance += 1
                            } else if input[currentIndex] == .closingBracket {
                                tagsBalance -= 1
                            }
                            if tagsBalance < 0 {
                                let attributeTextWithTags = AttributedString(original[attributeStartIndex..<currentIndex])
                                advanceIndex()
                                return .openingTag(tag == .spoiler ? .spoiler : .quote, NSAttributedString(attributeTextWithTags))
                            }
                            advanceIndex()
                        }
                    } else {
                        // Ищем ближайшую закрывающую скобку "]"
                        while currentIndex < input.endIndex, input[currentIndex] != .closingBracket {
                            advanceIndex()
                        }
                        
                        // Создаем атрибут начиная с "=" и заканчивая "]"
                        tagAttribute = input[attributeStartIndex..<currentIndex].toString()
                    }
                }
                
                // Ищем ближайшую закрывающую скобку "]", записываем как открывающий тег
                if currentIndex < input.endIndex, input[currentIndex] == .closingBracket {
                    advanceIndex()
                    if tag == .code {
                        codeTagDepth += 1
                    }
                    return .openingTag(tag, tagAttribute.map { NSAttributedString(string: $0) })
                } else {
                    return recoverAsText(from: parseStartIndex)
                }
            }
        } else {
            let textStartIndex = currentIndex
            return scanForText(textStartIndex: textStartIndex)
        }
    }
    
    
    private mutating func scanForText(textStartIndex: AttributedString.UnicodeScalarView.Index, layer: Int = 0) -> BBAttributedToken? {
        // FIXME: Fix for MIUI page 6, investigate later
        guard layer < 160 else { return .text(NSAttributedString(AttributedString(original[textStartIndex..<currentIndex]))) }
        
        if codeTagDepth > 0 {
            scanUntil(.openingBracket)
        } else {
            scanUntil { $0 == .openingBracket || Self.smilesByFirstScalar[$0] != nil }
        }
        
        guard currentIndex < input.endIndex else {
            // TODO: Hotfix, revisit
            let text = AttributedString(original[textStartIndex..<currentIndex])
            return .text(NSAttributedString(text))
        }
        
        if input[currentIndex] == .openingBracket {
            let text = AttributedString(original[textStartIndex..<currentIndex])
            return .text(NSAttributedString(text))
        } else {
            if let smile = scanForSmile() {
                if textStartIndex == currentIndex {
                    for _ in 0..<smile.code.count {
                        advanceIndex()
                    }
                    return .openingTag(.smile, NSAttributedString(string: smile.code))
                } else {
                    let text = AttributedString(original[textStartIndex..<currentIndex])
                    return .text(NSAttributedString(text))
                }
            } else {
                advanceIndex()
                return scanForText(textStartIndex: textStartIndex, layer: layer + 1)
            }
        }
    }
    
    private func scanForSmile() -> BBSmile? {
        let hasLeadingBoundary = previousChar?.properties.isWhitespace ?? true
        let remaining = input[currentIndex...]
        return Self.smilesByFirstScalar[input[currentIndex]]?.first { smile in
            let code = smile.code.unicodeScalars
            guard remaining.starts(with: code) else { return false }
            if code.first == .colon && code.last == .colon { return true }
            guard hasLeadingBoundary else { return false }
            return remaining.dropFirst(code.count).first?.properties.isWhitespace ?? true
        }
    }
    
    private mutating func scanUntil(_ unicodeScalar: UnicodeScalar) {
        while currentIndex < input.endIndex && (unicodeScalar != input[currentIndex]) {
            advanceIndex()
        }
    }

    private mutating func scanUntil(_ predicate: (UnicodeScalar) -> Bool) {
        while currentIndex < input.endIndex && !predicate(input[currentIndex]) {
            advanceIndex()
        }
    }
    
    private mutating func advanceIndex() {
        currentIndex = input.index(after: currentIndex)
    }
    
    private mutating func recoverAsText(from startIndex: AttributedString.UnicodeScalarView.Index) -> BBAttributedToken {
        let text = AttributedString(original[startIndex..<input.endIndex])
        currentIndex = input.endIndex
        return .text(NSAttributedString(text))
    }
}

extension BidirectionalCollection where Element == UnicodeScalar {
    func toString() -> String {
        return String(String.UnicodeScalarView(self)) // TODO: Revisit performance-wise
    }
    
    func toAttributedString() -> AttributedString {
        return AttributedString(map { Character($0) }) // TODO: Revisit performance-wise
    }
}

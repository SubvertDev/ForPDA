//
//  CopyableRichTextView.swift
//  SharedUI
//
//  Created by Ilia Lubianoi on 03.12.2026.
//

import RichTextKit
import UIKit
import UniformTypeIdentifiers

final class CopyableRichTextView: RichTextView {
    override func copy(_ sender: Any?) {
        if !copySelectionWithAttachmentText() {
            super.copy(sender)
        }
    }

    override func copySelection() {
        if !copySelectionWithAttachmentText() {
            super.copySelection()
        }
    }

    private func copySelectionWithAttachmentText() -> Bool {
        guard let attributedText,
              let selection = Self.selectionWithAttachmentText(in: attributedText, range: selectedRange)
        else { return false }

        let range = NSRange(location: 0, length: selection.length)
        let hasAttachments = selection.containsAttachments(in: range)
        let richType: UTType = hasAttachments ? .rtfd : .rtf
        let documentType: NSAttributedString.DocumentType = hasAttachments ? .rtfd : .rtf
        var item: [String: Any] = [
            UTType.utf8PlainText.identifier: selection.string.replacingOccurrences(of: "\u{FFFC}", with: "")
        ]
        item[richType.identifier] = try? selection.data(from: range, documentAttributes: [.documentType: documentType])
        UIPasteboard.general.items = [item]
        return true
    }

    static func selectionWithAttachmentText(in text: NSAttributedString, range: NSRange) -> NSAttributedString? {
        guard range.location >= 0, range.location <= text.length,
              range.length > 0, range.length <= text.length - range.location
        else { return nil }

        let selection = NSMutableAttributedString(attributedString: text.attributedSubstring(from: range))
        let selectedRange = NSRange(location: 0, length: selection.length)
        var replacements: [(NSRange, String)] = []
        selection.enumerateAttribute(.attachment, in: selectedRange) { value, range, _ in
            if let copyText = (value as? AsyncTextAttachment)?.copyText {
                replacements.append((range, copyText))
            }
        }
        guard !replacements.isEmpty else { return nil }

        for (range, copyText) in replacements.reversed() {
            var attributes = selection.attributes(at: range.location, effectiveRange: nil)
            attributes.removeValue(forKey: .attachment)
            let replacement = NSAttributedString(string: copyText, attributes: attributes)
            selection.replaceCharacters(in: range, with: replacement)
        }
        return selection
    }
}

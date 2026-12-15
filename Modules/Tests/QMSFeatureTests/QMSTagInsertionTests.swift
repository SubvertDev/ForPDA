//
//  QMSTagInsertionTests.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation
import Testing

@testable import QMSFeature

@Suite("QMS tag insertion")
struct QMSTagInsertionTests {

    private func apply(_ open: String, _ close: String, to text: String, selection: NSRange) -> (String, NSRange) {
        let edit = QMSTagInsertion(id: 0, open: open, close: close).edit(in: text, selection: selection)
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        return (result, edit.selection)
    }

    @Test("Empty pair goes to the caret, caret ends up inside it")
    func insertsPairAtCaret() {
        let (text, selection) = apply("[b]", "[/b]", to: "hello world", selection: NSRange(location: 6, length: 0))
        #expect(text == "hello [b][/b]world")
        #expect(selection == NSRange(location: 9, length: 0))
    }

    @Test("Selection is wrapped and stays selected")
    func wrapsSelection() {
        let (text, selection) = apply("[i]", "[/i]", to: "hello world", selection: NSRange(location: 6, length: 5))
        #expect(text == "hello [i]world[/i]")
        #expect(selection == NSRange(location: 9, length: 5))
    }

    @Test("Works on empty text")
    func emptyText() {
        let (text, selection) = apply("[quote]", "[/quote]", to: "", selection: NSRange(location: 0, length: 0))
        #expect(text == "[quote][/quote]")
        #expect(selection == NSRange(location: 7, length: 0))
    }

    @Test("Ranges are counted in UTF-16 like UITextView does")
    func countsUTF16() {
        // The emoji takes two UTF-16 units, the selection starts right after it
        let (text, selection) = apply("[s]", "[/s]", to: "😀ab", selection: NSRange(location: 2, length: 2))
        #expect(text == "😀[s]ab[/s]")
        #expect(selection == NSRange(location: 5, length: 2))
    }

    @Test("Selection out of text bounds is clamped")
    func clampsStaleSelection() {
        let (text, selection) = apply("[u]", "[/u]", to: "ab", selection: NSRange(location: 10, length: 3))
        #expect(text == "ab[u][/u]")
        #expect(selection == NSRange(location: 5, length: 0))
    }
}

//
//  CopyableRichTextEditor.swift
//  SharedUI
//
//  Created by Ilia Lubianoi on 03.12.2026.
//

import RichTextKit
import SwiftUI

struct CopyableRichTextEditor: UIViewRepresentable {
    
    @Environment(\.richTextEditorConfig) private var config
    @Environment(\.richTextEditorStyle) private var style
    @Binding var text: NSAttributedString
    let configure: (RichTextView) -> Void

    func makeCoordinator() -> RichTextCoordinator {
        let container = NSTextContainer()
        container.widthTracksTextView = true
        let layoutManager = InlineBackgroundLayoutManager()
        layoutManager.addTextContainer(container)
        let storage = NSTextStorage()
        storage.addLayoutManager(layoutManager)
        return RichTextCoordinator(
            text: $text,
            textView: CopyableRichTextView(frame: .zero, textContainer: container),
            richTextContext: RichTextContext()
        )
    }

    func makeUIView(context: Context) -> RichTextView {
        let view = context.coordinator.textView
        view.setup(with: text, format: .archivedData)
        view.configuration = config
        view.theme = style
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = .zero
        configure(view)
        return view
    }

    func updateUIView(_ uiView: RichTextView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: RichTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }
}

private final class InlineBackgroundLayoutManager: NSLayoutManager {
    private var drawingOrigin: CGPoint?

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: CGPoint) {
        drawingOrigin = origin
        defer { drawingOrigin = nil }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    override func fillBackgroundRectArray(
        _ rectArray: UnsafePointer<CGRect>,
        count rectCount: Int,
        forCharacterRange charRange: NSRange,
        color: UIColor
    ) {
        guard let origin = drawingOrigin,
              let context = UIGraphicsGetCurrentContext(),
              let textStorage,
              charRange.length > 0, charRange.location < textStorage.length,
              charRange.length <= textStorage.length - charRange.location,
              let container = textContainers.first,
              let background = textStorage.attribute(
                .backgroundColor, at: charRange.location, effectiveRange: nil
              ) as? UIColor,
              background.resolvedColor(with: .current) == color.resolvedColor(with: .current)
        else {
            super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
            return
        }

        let glyphs = glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
        var firstLine = NSRange()
        if glyphs.length > 0 {
            _ = lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: &firstLine)
        }
        guard glyphs.length > 0, NSMaxRange(glyphs) > NSMaxRange(firstLine) else {
            super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
            return
        }

        // A range that crosses a wrap includes the alignment gaps unless measured one line at a time.
        var clips: [CGRect] = []
        enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, lineGlyphs, _ in
            self.enumerateEnclosingRects(
                forGlyphRange: NSIntersectionRange(lineGlyphs, glyphs),
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: container
            ) { rect, _ in
                clips.append(rect.offsetBy(dx: origin.x, dy: origin.y))
            }
        }

        context.saveGState()
        context.clip(to: clips)
        super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
        context.restoreGState()
    }
}

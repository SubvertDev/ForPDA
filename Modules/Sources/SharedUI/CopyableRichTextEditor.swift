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
        RichTextCoordinator(
            text: $text,
            textView: CopyableRichTextView(usingTextLayoutManager: false),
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

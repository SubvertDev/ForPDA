//
//  QMSComposerTextView.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import SwiftUI
import UIKit

/// SwiftUI `TextField` doesn't expose the selection before iOS 18, and BB tags have to wrap it.
struct QMSComposerTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var isFocused: Bool
    let tagInsertion: QMSTagInsertion?
    let placeholder: String
    var maxLines = 6

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        // BB attributes need straight quotes: [url="..."]
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.text = text

        addPlaceholder(context.coordinator.placeholderLabel, to: view)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self

        // Text changes from outside only when the draft is reset after sending
        if view.text != text, view.markedTextRange == nil {
            view.text = text
            coordinator.placeholderLabel.isHidden = !text.isEmpty
        }
        if let tagInsertion, tagInsertion.id != coordinator.appliedTagId {
            coordinator.appliedTagId = tagInsertion.id
            // Applied on the next run loop: the edit reports back to the state, which can't change mid-update
            DispatchQueue.main.async { Self.apply(tagInsertion, to: view) }
        }
        if isFocused, !view.isFirstResponder {
            // Becoming first responder in the middle of a view update is ignored
            DispatchQueue.main.async { view.becomeFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }

        let lineHeight = view.font?.lineHeight ?? 20
        let maxHeight = ceil(lineHeight * CGFloat(maxLines))
        let fittingHeight = ceil(view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)

        // Grows with the text up to `maxLines`, scrolls after that
        view.isScrollEnabled = fittingHeight > maxHeight
        return CGSize(width: width, height: min(max(fittingHeight, ceil(lineHeight)), maxHeight))
    }

    func makeCoordinator() -> Coordinator {
        // A request left in the state from before the view was recreated must not be applied again
        Coordinator(parent: self, appliedTagId: tagInsertion?.id)
    }

    /// Goes through the text input system like typing does: the keyboard stays in sync and the edit can be undone
    private static func apply(_ insertion: QMSTagInsertion, to view: UITextView) {
        let edit = insertion.edit(in: view.text, selection: view.selectedRange)
        guard let start = view.position(from: view.beginningOfDocument, offset: edit.range.location),
              let end = view.position(from: start, offset: edit.range.length),
              let range = view.textRange(from: start, to: end)
        else { return }

        view.replace(range, withText: edit.replacement)
        view.selectedRange = edit.selection
    }

    private func addPlaceholder(_ label: UILabel, to view: UITextView) {
        label.text = placeholder
        label.font = view.font
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .placeholderText
        label.isHidden = !text.isEmpty
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.topAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor)
        ])
    }
}

// MARK: - Coordinator

extension QMSComposerTextView {

    final class Coordinator: NSObject, UITextViewDelegate {

        var parent: QMSComposerTextView
        var appliedTagId: Int?
        let placeholderLabel = UILabel()

        init(parent: QMSComposerTextView, appliedTagId: Int?) {
            self.parent = parent
            self.appliedTagId = appliedTagId
        }

        func textViewDidChange(_ textView: UITextView) {
            placeholderLabel.isHidden = !textView.text.isEmpty
            parent.text = textView.text
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused { parent.isFocused = false }
        }
    }
}

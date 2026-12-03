//
//  SmileAnimationOverlay.swift
//  SharedUI
//
//  Created by Ilia Lubianoi on 03.12.2026.
//

import NukeUI
import UIKit

final class SmileAnimationOverlay: UIView {
    private struct Entry {
        let original: SmileAttachment
        let placeholder: AsyncTextAttachment
        let view: AnimatedImageView
    }

    private static let clearImage = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }

    private weak var textView: UITextView?
    private var entries: [NSRange: Entry] = [:]

    init(textView: UITextView) {
        self.textView = textView
        super.init(frame: CGRect(origin: .zero, size: textView.bounds.size))
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ container: ImageContainer, replacing smile: SmileAttachment, at range: NSRange) {
        guard let textView, attachment(at: range) === smile else { return }

        let imageView = AnimatedImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.playerOptions.loopCount = .infinite
        imageView.image = container.image
        imageView.animation = container.animation

        // Keep the inline glyph and its Dynamic Type size while the view draws the frames.
        let placeholder = AsyncTextAttachment(image: Self.clearImage, displaySize: smile.displaySize)
        placeholder.displaySizeTextStyle = smile.displaySizeTextStyle
        placeholder.centersOnText = smile.centersOnText
        placeholder.copyText = smile.copyText
        entries[range] = Entry(original: smile, placeholder: placeholder, view: imageView)
        textView.textStorage.addAttribute(.attachment, value: placeholder, range: range)
        addSubview(imageView)
        if superview == nil { textView.addSubview(self) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let textView else { return }
        let manager = textView.layoutManager
        let container = textView.textContainer
        manager.ensureLayout(for: container)

        for (range, entry) in entries where attachment(at: range) === entry.placeholder {
            let glyph = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyph.length > 0 else { continue }
            let index = glyph.location
            let line = manager.lineFragmentRect(forGlyphAt: index, effectiveRange: nil)
            // TextKit includes the attachment's vertical offset in this location.
            let location = manager.location(forGlyphAt: index)
            let size = manager.attachmentSize(forGlyphAt: index)
            entry.view.frame = CGRect(
                x: line.minX + location.x + textView.textContainerInset.left,
                y: line.minY + location.y + textView.textContainerInset.top - size.height,
                width: size.width,
                height: size.height
            )
        }
    }

    func restoreAttachments() {
        if let textView {
            for (range, entry) in entries where attachment(at: range) === entry.placeholder {
                textView.textStorage.addAttribute(.attachment, value: entry.original, range: range)
            }
        }
        removeFromSuperview()
    }

    private func attachment(at range: NSRange) -> NSTextAttachment? {
        guard let storage = textView?.textStorage, NSMaxRange(range) <= storage.length else { return nil }
        return storage.attribute(.attachment, at: range.location, effectiveRange: nil) as? NSTextAttachment
    }
}

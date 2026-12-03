//
//  SmileAttachment.swift
//  SharedUI
//
//  Created by Ilia Lubianoi on 03.12.2026.
//

import NukeUI
import UIKit

public final class SmileAttachment: AsyncTextAttachment, @unchecked Sendable {
    private let animationURL: URL

    public init(poster: UIImage, displaySize: CGSize, animationURL: URL) {
        self.animationURL = animationURL
        super.init(image: poster, displaySize: displaySize)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @MainActor
    static func playAll(in textView: UITextView) async {
        guard let text = textView.attributedText, text.length > 0 else { return }
        var smiles: [(SmileAttachment, NSRange)] = []
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if let smile = value as? SmileAttachment {
                smiles.append((smile, range))
            }
        }
        guard !smiles.isEmpty else { return }

        let overlay = SmileAnimationOverlay(textView: textView)
        defer { overlay.restoreAttachments() }

        await withTaskGroup(of: (Int, ImageContainer?).self) { group in
            for (index, (smile, _)) in smiles.enumerated() {
                let url = smile.animationURL
                group.addTask {
                    guard !Task.isCancelled else { return (index, nil) }
                    let request = ImageRequest(url: url, priority: .low)
                    let task = ImagePipeline.shared.imageTask(with: request)
                    let response = try? await task.response
                    return (index, response?.container)
                }
            }
            for await (index, container) in group {
                guard let container, container.animation != nil, !Task.isCancelled else { continue }
                let (smile, range) = smiles[index]
                overlay.show(container, replacing: smile, at: range)
            }
        }

        guard overlay.superview != nil else { return }
        // The SwiftUI task cancels this wait when the post disappears or playback is disabled.
        let lifetime = AsyncStream<Never> { _ in }
        for await _ in lifetime {}
    }
}

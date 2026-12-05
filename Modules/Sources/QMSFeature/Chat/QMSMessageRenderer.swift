//
//  QMSMessageRenderer.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation
import Models
import SharedUI
import TopicBuilder

struct QMSRenderInput: Hashable, Sendable {
    let id: Int
    let text: String
    let inlineAttachments: [Attachment]
}

struct QMSRenderedText: Equatable, Sendable {
    let text: AttributedString
    let nodes: [UITopicType]?
}

/// BB rendering is the slowest part of building the feed, and the feed is rebuilt
/// on every snapshot, so each message is rendered once and taken from the cache after that.
final class QMSMessageRenderer: @unchecked Sendable {

    static let shared = QMSMessageRenderer()

    private let lock = NSLock()
    private var cache: [QMSRenderInput: QMSRenderedText] = [:]
    private let limit: Int
    private let renderText: (String) -> AttributedString
    private let buildNodes: (String, [Attachment]) -> [UITopicType]

    init(
        limit: Int = 3000,
        renderText: @escaping (String) -> AttributedString = { QMSBuilder(text: $0).build() },
        buildNodes: @escaping (String, [Attachment]) -> [UITopicType] = { text, attachments in
            TopicNodeBuilder(text: text, attachments: attachments).build()
        }
    ) {
        self.limit = limit
        self.renderText = renderText
        self.buildNodes = buildNodes
    }

    func render(_ input: QMSRenderInput) -> QMSRenderedText {
        if let cached = lock.withLock({ cache[input] }) {
            return cached
        }
        let rendered = QMSRenderedText(text: underlineLinks(renderText(input.text)), nodes: nodes(for: input))
        lock.withLock {
            if cache.count >= limit {
                cache.removeAll(keepingCapacity: true)
            }
            cache[input] = rendered
        }
        return rendered
    }

    private func nodes(for input: QMSRenderInput) -> [UITopicType]? {
        guard !input.text.isEmpty else { return nil }
        let nodes = buildNodes(input.text, input.inlineAttachments)
        // Plain formatted text is cheaper to show as a single Text
        if nodes.count == 1, case .text = nodes[0] {
            return nil
        }
        return nodes
    }

    private func underlineLinks(_ text: AttributedString) -> AttributedString {
        var text = text
        for (link, range) in text.runs[\.link] where link != nil {
            text[range].underlineStyle = .single
        }
        return text
    }
}

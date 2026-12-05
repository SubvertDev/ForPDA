//
//  QMSChatItem.swift
//  QMSFeature
//

import Foundation
import Models
import QMSClient
import SharedUI
import TopicBuilder

/// Row of the chat feed.
public struct QMSChatItem: Identifiable, Equatable, Sendable {

    public enum Kind: Equatable, Sendable {
        case loadingOlder
        case day(Date)
        case message(QMSChatMessage)
    }

    public let id: String
    public let kind: Kind

    static let loadingOlder = QMSChatItem(id: "loading", kind: .loadingOlder)

    static func day(_ date: Date) -> QMSChatItem {
        QMSChatItem(id: "day-\(Int(date.timeIntervalSince1970))", kind: .day(date))
    }

    static func message(_ message: QMSChatMessage) -> QMSChatItem {
        if let outgoingId = message.outgoingId {
            return QMSChatItem(id: "outgoing-\(outgoingId.uuidString)", kind: .message(message))
        }
        return QMSChatItem(id: "message-\(message.id)", kind: .message(message))
    }
}

public struct QMSChatMessage: Equatable, Sendable {

    public enum Status: Equatable, Sendable {
        case none
        case sending
        case failed
        case sent
        case read
    }

    /// Server id, 0 for messages that are not confirmed yet
    public let id: Int
    /// Local id of a message sent from this device and not confirmed by the server yet
    public var outgoingId: UUID? = nil
    /// Rendered BB text, computed once per message text
    public let text: AttributedString
    public let date: Date
    public let isMine: Bool
    public let status: Status
    /// Partner avatar is shown at the last message of a group
    public let avatarUrl: URL?
    public let isFirstInGroup: Bool
    public let isLastInGroup: Bool

    /// BB blocks (quotes, code, spoilers...) of a message that is not just formatted text, nil otherwise
    public var nodes: [UITopicType]? = nil

    /// Text for copying
    public var plainText: String {
        String(text.characters)
    }
}

// MARK: - Builder

enum QMSChatItemsBuilder {

    /// - Parameters:
    ///   - render: converts raw message text to displayed text
    static func build(
        messages: [QMSMessage],
        outgoing: [QMSOutgoingMessage] = [],
        chat: QMSChat,
        currentUserId: Int,
        isLoadingOlder: Bool,
        calendar: Calendar = .current,
        render: (QMSRenderInput) -> QMSRenderedText
    ) -> [QMSChatItem] {
        var items: [QMSChatItem] = []
        items.reserveCapacity(messages.count + 8)
        if isLoadingOlder {
            items.append(.loadingOlder)
        }

        // Last `unreadCount` messages of the current user are not read by partner yet
        let unreadStart = max(messages.count - chat.unreadCount, 0)

        // Outgoing messages go last, as messages of the current user
        struct Row {
            let outgoing: QMSOutgoingMessage?
            let senderId: Int
            let date: Date
            let input: QMSRenderInput
            var id: Int { input.id }
        }
        let rows = messages.map { message in
            let inline = message.inlineAttachmentIds
            return Row(outgoing: nil, senderId: message.senderId, date: message.date, input: QMSRenderInput(
                id: message.id,
                text: message.text,
                inlineAttachments: message.attachments.filter { inline.contains($0.id) },
                linkedAttachments: message.attachments
                    .filter { !inline.contains($0.id) }
                    .map { QMSOutgoingMessage.Attachment(id: $0.id, name: $0.name) }
            ))
        } + outgoing.map { message in
            Row(outgoing: message, senderId: currentUserId, date: message.date, input: QMSRenderInput(
                id: 0,
                text: message.text,
                inlineAttachments: [],
                linkedAttachments: message.attachments
            ))
        }

        for (index, message) in rows.enumerated() {
            let previous = index > 0 ? rows[index - 1] : nil
            let next = index + 1 < rows.count ? rows[index + 1] : nil

            let isNewDay = previous.map { !calendar.isDate($0.date, inSameDayAs: message.date) } ?? true
            if isNewDay {
                items.append(.day(calendar.startOfDay(for: message.date)))
            }

            let isFirstInGroup = isNewDay || previous?.senderId != message.senderId
            let isLastInGroup = next.map {
                $0.senderId != message.senderId || !calendar.isDate($0.date, inSameDayAs: message.date)
            } ?? true

            let isMine = message.senderId == currentUserId
            let status: QMSChatMessage.Status
            switch message.outgoing?.state {
            case .sending: status = .sending
            case .failed: status = .failed
            case .sent: status = .sent
            case nil: status = isMine ? (index >= unreadStart ? .sent : .read) : .none
            }

            let rendered = render(message.input)
            items.append(.message(QMSChatMessage(
                id: message.id,
                outgoingId: message.outgoing?.id,
                text: rendered.text,
                date: message.date,
                isMine: isMine,
                status: status,
                avatarUrl: isMine || !isLastInGroup ? nil : (chat.avatarUrl ?? Links.defaultQMSAvatar),
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup,
                nodes: rendered.nodes
            )))
        }
        return items
    }
}

// MARK: - Renderer

/// What a message bubble is rendered from.
struct QMSRenderInput: Hashable, Sendable {
    let id: Int
    /// Raw BB text
    let text: String
    /// Attachments referenced in the text itself
    let inlineAttachments: [Attachment]
    /// Attachments not referenced in the text, shown as download links above it
    let linkedAttachments: [QMSOutgoingMessage.Attachment]
    
    var linksText: String {
        linkedAttachments.map { "[attachment=\($0.name),\($0.id)]" }.joined(separator: "\n\n")
    }
    
    /// Text with links, rendered as formatted text
    var processedText: String {
        let links = linksText
        if links.isEmpty { return text }
        return text.isEmpty ? links : links + "\n\n" + text
    }
}

struct QMSRenderedText: Equatable, Sendable {
    /// Formatted text, also used for copying
    let text: AttributedString
    /// Present only when the message has BB blocks that formatted text can't show
    let nodes: [UITopicType]?
}

/// Caches rendered messages, BB rendering is the most expensive part of building the feed.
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
        let rendered = QMSRenderedText(text: underlineLinks(renderText(input.processedText)), nodes: nodes(for: input))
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
        if nodes.count == 1, case .text = nodes[0] {
            // Just formatted text, fast path renders it
            return nil
        }
        let links = input.linksText
        return links.isEmpty ? nodes : [.text(underlineLinks(renderText(links)))] + nodes
    }
    
    private func underlineLinks(_ text: AttributedString) -> AttributedString {
        var text = text
        for (link, range) in text.runs[\.link] where link != nil {
            text[range].underlineStyle = .single
        }
        return text
    }
}

// MARK: - Helpers

extension QMSMessage {
    /// Ids of attachments referenced in the text via `[attachment="id:name"]`
    var inlineAttachmentIds: Set<Int> {
        guard text.contains("attachment") else { return [] }
        let regex = try? NSRegularExpression(pattern: #"\[attachment=(?:"|&quot;)?(\d+)"#, options: .caseInsensitive)
        let range = NSRange(text.startIndex..., in: text)
        let ids = regex?.matches(in: text, range: range).compactMap { match -> Int? in
            guard let idRange = Range(match.range(at: 1), in: text) else { return nil }
            return Int(text[idRange])
        } ?? []
        return Set(ids)
    }
}

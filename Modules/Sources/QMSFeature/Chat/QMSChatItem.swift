//
//  QMSChatItem.swift
//  QMSFeature
//

import Foundation
import Models
import QMSClient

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
        render: (_ id: Int, _ text: String) -> AttributedString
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
            let id: Int
            let outgoing: QMSOutgoingMessage?
            let senderId: Int
            let date: Date
            let text: String
        }
        let rows = messages.map {
            Row(id: $0.id, outgoing: nil, senderId: $0.senderId, date: $0.date, text: $0.processedText)
        } + outgoing.map {
            Row(id: 0, outgoing: $0, senderId: currentUserId, date: $0.date, text: $0.processedText)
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

            items.append(.message(QMSChatMessage(
                id: message.id,
                outgoingId: message.outgoing?.id,
                text: render(message.id, message.text),
                date: message.date,
                isMine: isMine,
                status: status,
                avatarUrl: isMine || !isLastInGroup ? nil : (chat.avatarUrl ?? Links.defaultQMSAvatar),
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup
            )))
        }
        return items
    }
}

// MARK: - Renderer

/// Caches rendered message texts, BB rendering is the most expensive part of building the feed.
final class QMSMessageRenderer: @unchecked Sendable {

    static let shared = QMSMessageRenderer()

    private struct Key: Hashable {
        let id: Int
        let text: String
    }

    private let lock = NSLock()
    private var cache: [Key: AttributedString] = [:]
    private let limit: Int
    private let renderText: (String) -> AttributedString

    init(limit: Int = 3000, renderText: @escaping (String) -> AttributedString = { QMSBuilder(text: $0).build() }) {
        self.limit = limit
        self.renderText = renderText
    }

    func render(id: Int, text: String) -> AttributedString {
        let key = Key(id: id, text: text)
        if let cached = lock.withLock({ cache[key] }) {
            return cached
        }
        var rendered = renderText(key.text)
        for (link, range) in rendered.runs[\.link] where link != nil {
            rendered[range].underlineStyle = .single
        }
        lock.withLock {
            if cache.count >= limit {
                cache.removeAll(keepingCapacity: true)
            }
            cache[key] = rendered
        }
        return rendered
    }
}

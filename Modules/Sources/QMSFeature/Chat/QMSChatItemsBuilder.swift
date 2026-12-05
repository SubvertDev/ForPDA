//
//  QMSChatItemsBuilder.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation
import Models
import QMSClient
import SharedUI

enum QMSChatItemsBuilder {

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

        // Server doesn't send read state per message, only how many of the last ones are unread
        let unreadStart = max(messages.count - chat.unreadCount, 0)

        let rows = messages.map(Row.init) + outgoing.map { Row($0, senderId: currentUserId) }

        for (index, row) in rows.enumerated() {
            let previous = index > 0 ? rows[index - 1] : nil
            let next = index + 1 < rows.count ? rows[index + 1] : nil

            let isNewDay = previous.map { !calendar.isDate($0.date, inSameDayAs: row.date) } ?? true
            if isNewDay {
                items.append(.day(calendar.startOfDay(for: row.date)))
            }

            let isFirstInGroup = isNewDay || previous?.senderId != row.senderId
            let isLastInGroup = next.map {
                $0.senderId != row.senderId || !calendar.isDate($0.date, inSameDayAs: row.date)
            } ?? true

            let isMine = row.senderId == currentUserId
            let status: QMSChatMessage.Status
            switch row.outgoing?.state {
            case .sending: status = .sending
            case .failed:  status = .failed
            case .sent:    status = .sent
            case nil:      status = isMine ? (index >= unreadStart ? .sent : .read) : .none
            }

            let rendered = render(row.input)
            items.append(.message(QMSChatMessage(
                id: row.input.id,
                outgoingId: row.outgoing?.id,
                text: rendered.text,
                date: row.date,
                isMine: isMine,
                status: status,
                avatarUrl: isMine || !isLastInGroup ? nil : (chat.avatarUrl ?? Links.defaultQMSAvatar),
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup,
                nodes: rendered.nodes,
                images: row.images,
                files: row.files
            )))
        }
        return items
    }
}

// MARK: - Row

private struct Row {
    let outgoing: QMSOutgoingMessage?
    let senderId: Int
    let date: Date
    let input: QMSRenderInput
    var images: [QMSChatImage] = []
    var files: [QMSChatFile] = []

    init(_ message: QMSMessage) {
        // Attachments referenced in the text are drawn in place, the rest go above the text
        let inlineIds = message.inlineAttachmentIds
        let attached = message.attachments.filter { !inlineIds.contains($0.id) }
        let images = attached.compactMap(QMSChatImage.init)
        let imageIds = Set(images.map(\.id))

        outgoing = nil
        senderId = message.senderId
        date = message.date
        input = QMSRenderInput(
            id: message.id,
            text: message.text,
            inlineAttachments: message.attachments.filter { inlineIds.contains($0.id) }
        )
        self.images = images
        files = attached
            .filter { !imageIds.contains($0.id) }
            .map { QMSChatFile(id: $0.id, name: $0.name, size: $0.size > 0 ? $0.sizeString : nil) }
    }

    init(_ message: QMSOutgoingMessage, senderId: Int) {
        // Image previews are unknown until the server confirms the message, so everything is a file for now
        outgoing = message
        self.senderId = senderId
        date = message.date
        input = QMSRenderInput(id: 0, text: message.text, inlineAttachments: [])
        files = message.attachments.map { QMSChatFile(id: $0.id, name: $0.name, size: nil) }
    }
}

// MARK: - Inline attachments

extension QMSMessage {
    /// Ids from `[attachment="id:name"]` tags in the text
    var inlineAttachmentIds: Set<Int> {
        guard text.contains("attachment") else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        let ids = Self.inlineAttachmentRegex.matches(in: text, range: range).compactMap { match -> Int? in
            guard let idRange = Range(match.range(at: 1), in: text) else { return nil }
            return Int(text[idRange])
        }
        return Set(ids)
    }

    private static let inlineAttachmentRegex = try! NSRegularExpression(
        pattern: #"\[attachment=(?:"|&quot;)?(\d+)"#,
        options: .caseInsensitive
    )
}

//
//  QMSChatItem.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation
import Models
import SharedUI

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

// MARK: - Message

public struct QMSChatMessage: Equatable, Sendable {

    public enum Status: Equatable, Sendable {
        case none
        case sending
        case failed
        case sent
        case read
    }

    /// 0 until the server confirms the message
    public let id: Int
    public var outgoingId: UUID? = nil
    public let text: AttributedString
    public let date: Date
    public let isMine: Bool
    public let status: Status
    /// Set only on the last message of a partner's group
    public let avatarUrl: URL?
    public let isFirstInGroup: Bool
    public let isLastInGroup: Bool
    /// nil when the message is plain formatted text and `text` is enough to show it
    public var nodes: [UITopicType]? = nil
    public var images: [QMSChatImage] = []
    public var files: [QMSChatFile] = []

    public var plainText: String {
        String(text.characters)
    }
}

// MARK: - Attachments

public struct QMSChatImage: Hashable, Sendable {
    public let id: Int
    public let url: URL
    public let fullUrl: URL?
    public let width: Int
    public let height: Int

    init?(_ attachment: Attachment) {
        guard attachment.type == .image, let metadata = attachment.metadata else { return nil }
        id = attachment.id
        url = metadata.url
        fullUrl = metadata.fullUrl
        width = metadata.width
        height = metadata.height
    }
}

public struct QMSChatFile: Hashable, Sendable {
    public let id: Int
    public let name: String
    /// Unknown until the server confirms the message
    public let size: String?
    public let url: URL?

    init(id: Int, name: String, size: String?) {
        self.id = id
        self.name = name
        self.size = size
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        self.url = URL(string: "https://4pda.to/forum/dl/post/\(id)/\(encodedName)")
    }

    var fileExtension: String {
        (name as NSString).pathExtension.uppercased()
    }
}

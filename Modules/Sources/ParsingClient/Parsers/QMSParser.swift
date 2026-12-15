//
//  QMSParser.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 17.11.2024.
//

import Foundation
import Models

public struct QMSChatParser {
    public static func parse(from string: String) throws -> QMSChat {
        try JSONDecoder.decodeResponse(QMSChatResponse.self, from: string).chat
    }
}

/**
 Dialog view response
 0. response header
 1. response header
 2. dialog id
 3. creation date
 4. last message date
 5. dialog name
 6. partner id
 7. partner name
 8. partner flag
 9. partner avatar url
 10. unknown
 11. total messages count
 12. unknown
 13. last message id
 14. unread messages count
 15. messages, see `QMSMessageResponse`
 */
struct QMSChatResponse: Decodable {
    let chat: QMSChat

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        try container.skip(2)
        chat = QMSChat(
            id: try container.decode(Int.self),
            creationDate: try container.decodeDate(),
            lastMessageDate: try container.decodeDate(),
            name: try container.decode(String.self),
            partnerId: try container.decode(Int.self),
            partnerName: try container.decode(String.self),
            flag: try container.decode(Int.self),
            avatarUrl: try container.decodeURL(),
            unknownId1: try container.decode(Int.self),
            totalCount: try container.decode(Int.self),
            unknownId2: try container.decode(Int.self),
            lastMessageId: try container.decode(Int.self),
            unreadCount: try container.decode(Int.self),
            messages: try container.decode([QMSMessageResponse].self).map(\.message)
        )
    }
}

/**
 Dialog message
 0. message id
 1. sender id
 2. date
 3. text
 4. attachments, same format as forum post attachments
 */
struct QMSMessageResponse: Decodable {
    let message: QMSMessage

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        let id = try container.decode(Int.self)
        let senderId = try container.decode(Int.self)
        let date = try container.decodeDate()
        let text = try container.decode(String.self)
        let attachmentsRaw = try container.decode([[JSONValue]].self)

        let attachments: [Attachment]
        do {
            attachments = try AttachmentParser.parseAttachment(attachmentsRaw.map { $0.map(\.anyValue) })
        } catch {
            throw DecodingError.dataCorrupted(.init(
                codingPath: container.codingPath,
                debugDescription: "Message \(id) has invalid attachments",
                underlyingError: error
            ))
        }

        message = QMSMessage(
            id: id,
            senderId: senderId,
            date: date,
            text: text,
            attachments: attachments
        )
    }
}

//
//  QMSListParser.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 17.11.2024.
//

import Foundation
import Models

public struct QMSUserParser {
    public static func parse(from string: String) throws -> QMSUser {
        let response = try JSONDecoder.decodeResponse(QMSUsersResponse.self, from: string)
        guard let user = response.users.first else {
            throw ParsingError.failedToCastFields
        }
        return user.makeUser(decodeName: false)
    }
}

public struct QMSListParser {
    public static func parse(from string: String) throws -> QMSList {
        let response = try JSONDecoder.decodeResponse(QMSUsersResponse.self, from: string)
        return QMSList(users: response.users.map { $0.makeUser(decodeName: true) })
    }
}

/**
 Dialogs list or single user info response
 0. response header
 1. response header
 2. users, see `QMSUserResponse`
 */
struct QMSUsersResponse: Decodable {
    let users: [QMSUserResponse]

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        try container.skip(2)
        users = try container.decode([QMSUserResponse].self)
    }
}

/**
 Dialog partner
 0. user id
 1. name
 2. flag
 3. avatar url, can be null
 4. last seen online date
 5. last message date
 6. unread messages count
 7. dialogs, see `QMSChatInfoResponse`
 */
struct QMSUserResponse: Decodable {
    let userId: Int
    let name: String
    let flag: Int
    let avatarUrl: URL?
    let lastSeenOnline: Date
    let lastMessageDate: Date
    let unreadCount: Int
    let chats: [QMSChatInfo]

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        userId = try container.decode(Int.self)
        name = try container.decode(String.self)
        flag = try container.decode(Int.self)
        avatarUrl = try container.decodeURL()
        lastSeenOnline = try container.decodeDate()
        lastMessageDate = try container.decodeDate()
        unreadCount = try container.decode(Int.self)
        chats = try container.decode([QMSChatInfoResponse].self).map(\.chat)
    }

    func makeUser(decodeName: Bool) -> QMSUser {
        QMSUser(
            userId: userId,
            name: decodeName ? name.convertCodes() : name,
            flag: flag,
            avatarUrl: avatarUrl,
            lastSeenOnline: lastSeenOnline,
            lastMessageDate: lastMessageDate,
            unreadCount: unreadCount,
            chats: chats
        )
    }
}

/**
 Dialog in list
 0. dialog id
 1. creation date
 2. last message date
 3. name
 4. total messages count
 5. unread messages count
 6. last message id
 */
struct QMSChatInfoResponse: Decodable {
    let chat: QMSChatInfo

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        chat = QMSChatInfo(
            id: try container.decode(Int.self),
            creationDate: try container.decodeDate(),
            lastMessageDate: try container.decodeDate(),
            name: try container.decode(String.self),
            totalCount: try container.decode(Int.self),
            unreadCount: try container.decode(Int.self),
            lastMessageId: try container.decode(Int.self)
        )
    }
}

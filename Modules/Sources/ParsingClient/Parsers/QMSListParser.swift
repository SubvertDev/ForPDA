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
        let users = try QMSListParser.parseUserRows(from: string)
        guard let user = users.first else {
            throw ParsingError.failedToCastFields
        }
        return try QMSListParser.parseUser(user, decodeName: false)
    }
}

public struct QMSListParser {
    public static func parse(from string: String) throws -> QMSList {
        let rows = try parseUserRows(from: string)
        let users = try rows.map { try parseUser($0, decodeName: true) }
        return QMSList(users: users)
    }

    fileprivate static func parseUserRows(from string: String) throws -> [[Any]] {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }

        let json: Any
        do {
            json = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw ParsingError.failedToSerializeData(error)
        }

        guard let array = json as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        guard let users = array[safe: 2] as? [[Any]] else {
            throw ParsingError.failedToCastFields
        }
        return users
    }

    fileprivate static func parseUser(_ user: [Any], decodeName: Bool) throws -> QMSUser {
        guard let userId = user[safe: 0] as? Int,
              let name = user[safe: 1] as? String,
              let flag = user[safe: 2] as? Int,
              let avatar = user[safe: 3],
              avatar is String || avatar is NSNull,
              let lastSeenOnline = user[safe: 4] as? TimeInterval,
              let lastMessageDate = user[safe: 5] as? TimeInterval,
              let unreadCount = user[safe: 6] as? Int,
              let chats = user[safe: 7] as? [[Any]] else {
            throw ParsingError.failedToCastFields
        }

        return QMSUser(
            userId: userId,
            name: decodeName ? name.convertCodes() : name,
            flag: flag,
            avatarUrl: (avatar as? String).flatMap { URL(string: $0) },
            lastSeenOnline: Date(timeIntervalSince1970: lastSeenOnline),
            lastMessageDate: Date(timeIntervalSince1970: lastMessageDate),
            unreadCount: unreadCount,
            chats: try parseChats(chats)
        )
    }

    public static func parseChats(_ array: [[Any]]) throws -> [QMSChatInfo] {
        return try array.map { chat in
            guard let id = chat[safe: 0] as? Int,
                  let creationDate = chat[safe: 1] as? TimeInterval,
                  let lastMessageDate = chat[safe: 2] as? TimeInterval,
                  let name = chat[safe: 3] as? String,
                  let totalCount = chat[safe: 4] as? Int,
                  let unreadCount = chat[safe: 5] as? Int,
                  let lastMessageId = chat[safe: 6] as? Int else {
                throw ParsingError.failedToCastFields
            }

            return QMSChatInfo(
                id: id,
                creationDate: Date(timeIntervalSince1970: creationDate),
                lastMessageDate: Date(timeIntervalSince1970: lastMessageDate),
                name: name,
                totalCount: totalCount,
                unreadCount: unreadCount,
                lastMessageId: lastMessageId
            )
        }
    }
}

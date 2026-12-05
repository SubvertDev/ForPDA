//
//  QMSParserTests.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import CustomDump
import Foundation
import Models
import Testing

@testable import ParsingClient

@Suite("QMS parsers")
struct QMSParserTests {

    // MARK: - Chat

    @Test("Chat with messages and attachments")
    func chat() throws {
        let response = """
        [5, 0, 77, 1700000000, 1700000600, "Dialog", 42, "Partner", 0, "https://4pda.to/a.jpg", 9, 2, 8, 1002, 1,
         [
          [1001, 42, 1700000100, "Hello", []],
          [1002, 1, 1700000600, "With file", [[300, 1, "pic.jpg", 1024, "https://4pda.to/pic.jpg", 640, 480, 7]]]
         ]
        ]
        """

        let chat = try QMSChatParser.parse(from: response)

        expectNoDifference(chat, QMSChat(
            id: 77,
            creationDate: Date(timeIntervalSince1970: 1700000000),
            lastMessageDate: Date(timeIntervalSince1970: 1700000600),
            name: "Dialog",
            partnerId: 42,
            partnerName: "Partner",
            flag: 0,
            avatarUrl: URL(string: "https://4pda.to/a.jpg"),
            unknownId1: 9,
            totalCount: 2,
            unknownId2: 8,
            lastMessageId: 1002,
            unreadCount: 1,
            messages: [
                QMSMessage(
                    id: 1001,
                    senderId: 42,
                    date: Date(timeIntervalSince1970: 1700000100),
                    text: "Hello",
                    attachments: []
                ),
                QMSMessage(
                    id: 1002,
                    senderId: 1,
                    date: Date(timeIntervalSince1970: 1700000600),
                    text: "With file",
                    attachments: [
                        Attachment(
                            id: 300,
                            type: .image,
                            name: "pic.jpg",
                            size: 1024,
                            metadata: .init(width: 640, height: 480, url: URL(string: "https://4pda.to/pic.jpg")!),
                            downloadCount: 7
                        )
                    ]
                )
            ]
        ))
    }

    @Test("Chat with empty or null avatar has no avatar url")
    func chatWithoutAvatar() throws {
        for avatar in ["\"\"", "null"] {
            let response = """
            [5, 0, 77, 1, 2, "Dialog", 42, "Partner", 0, \(avatar), 0, 0, 0, 0, 0, []]
            """
            #expect(try QMSChatParser.parse(from: response).avatarUrl == nil)
        }
    }

    @Test("Trailing unknown fields are ignored")
    func chatWithExtraFields() throws {
        let response = """
        [5, 0, 77, 1, 2, "Dialog", 42, "Partner", 0, "", 0, 0, 0, 0, 0, [[1, 2, 3, "text", [], "new field"]], {"new": 1}]
        """
        let chat = try QMSChatParser.parse(from: response)
        #expect(chat.messages.map(\.text) == ["text"])
    }

    @Test("Malformed chat responses throw instead of crashing", arguments: [
        "",
        "not json",
        "{}",
        "[5, 0]",
        // Dialog id is a string
        #"[5, 0, "77", 1, 2, "Dialog", 42, "Partner", 0, "", 0, 0, 0, 0, 0, []]"#,
        // Message without text
        #"[5, 0, 77, 1, 2, "Dialog", 42, "Partner", 0, "", 0, 0, 0, 0, 0, [[1, 2, 3]]]"#,
        // Unknown attachment type
        #"[5, 0, 77, 1, 2, "Dialog", 42, "Partner", 0, "", 0, 0, 0, 0, 0, [[1, 2, 3, "t", [[1, 9, "a", 1]]]]]"#,
    ])
    func malformedChat(response: String) {
        #expect(throws: ParsingError.self) {
            try QMSChatParser.parse(from: response)
        }
    }

    // MARK: - List

    @Test("List with users and dialogs")
    func list() throws {
        let response = """
        [3, 0, [
          [42, "Tom &amp; Jerry", 0, null, 1700000000, 1700000600, 2, [
            [77, 1699990000, 1700000600, "Dialog", 10, 2, 1002]
          ]],
          [43, "Empty", 1, "https://4pda.to/b.jpg", 1, 0, 0, []]
        ]]
        """

        let list = try QMSListParser.parse(from: response)

        expectNoDifference(list, QMSList(users: [
            QMSUser(
                userId: 42,
                name: "Tom & Jerry",
                flag: 0,
                avatarUrl: nil,
                lastSeenOnline: Date(timeIntervalSince1970: 1700000000),
                lastMessageDate: Date(timeIntervalSince1970: 1700000600),
                unreadCount: 2,
                chats: [
                    QMSChatInfo(
                        id: 77,
                        creationDate: Date(timeIntervalSince1970: 1699990000),
                        lastMessageDate: Date(timeIntervalSince1970: 1700000600),
                        name: "Dialog",
                        totalCount: 10,
                        unreadCount: 2,
                        lastMessageId: 1002
                    )
                ]
            ),
            QMSUser(
                userId: 43,
                name: "Empty",
                flag: 1,
                avatarUrl: URL(string: "https://4pda.to/b.jpg"),
                lastSeenOnline: Date(timeIntervalSince1970: 1),
                lastMessageDate: Date(timeIntervalSince1970: 0),
                unreadCount: 0,
                chats: []
            )
        ]))
    }

    @Test("Empty list")
    func emptyList() throws {
        #expect(try QMSListParser.parse(from: "[3, 0, []]").users.isEmpty)
    }

    @Test("Malformed list responses throw instead of crashing", arguments: [
        "[3, 0]",
        "[3, 0, {}]",
        #"[3, 0, [[42, "Name", 0, null, 1, 2, 3]]]"#,
        #"[3, 0, [[42, "Name", 0, null, 1, 2, 3, [[77, 1, 2, "Dialog", 10, 2]]]]]"#,
    ])
    func malformedList(response: String) {
        #expect(throws: ParsingError.self) {
            try QMSListParser.parse(from: response)
        }
    }

    // MARK: - User

    @Test("User info keeps name as is")
    func user() throws {
        let response = #"[3, 0, [[42, "Tom &amp; Jerry", 0, null, 1, 2, 0, []]]]"#
        let user = try QMSUserParser.parse(from: response)
        #expect(user.id == 42)
        #expect(user.name == "Tom &amp; Jerry")
    }

    @Test("User info without users throws")
    func userMissing() {
        #expect(throws: ParsingError.self) {
            try QMSUserParser.parse(from: "[3, 0, []]")
        }
    }
}

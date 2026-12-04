//
//  QMSChatItemsBuilderTests.swift
//  QMSFeatureTests
//

import Foundation
import Models
import QMSClient
import Testing

@testable import QMSFeature

@Suite("QMS chat items builder")
struct QMSChatItemsBuilderTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-12-01 00:00 UTC
    private let day1: TimeInterval = 1796083200
    private let me = 1
    private let partner = 2

    private func message(_ id: Int, from sender: Int, at time: TimeInterval) -> QMSMessage {
        QMSMessage(id: id, senderId: sender, date: Date(timeIntervalSince1970: time), text: "m\(id)", attachments: [])
    }

    private func chat(_ messages: [QMSMessage], unread: Int = 0) -> QMSChat {
        QMSChat(
            id: 7, creationDate: .distantPast, lastMessageDate: .distantPast, name: "Dialog",
            partnerId: partner, partnerName: "Partner", flag: 0, avatarUrl: URL(string: "https://4pda.to/a.jpg"),
            unknownId1: 0, totalCount: messages.count, unknownId2: 0, lastMessageId: 0, unreadCount: unread,
            messages: messages
        )
    }

    private func build(
        _ messages: [QMSMessage],
        outgoing: [QMSOutgoingMessage] = [],
        unread: Int = 0,
        isLoadingOlder: Bool = false
    ) -> [QMSChatItem] {
        QMSChatItemsBuilder.build(
            messages: messages,
            outgoing: outgoing,
            chat: chat(messages, unread: unread),
            currentUserId: me,
            isLoadingOlder: isLoadingOlder,
            calendar: calendar,
            render: { _, text in AttributedString(text) }
        )
    }

    private func messages(in items: [QMSChatItem]) -> [QMSChatMessage] {
        items.compactMap { if case let .message(message) = $0.kind { message } else { nil } }
    }

    @Test("Day headers are inserted when the day changes")
    func dayHeaders() {
        let items = build([
            message(1, from: partner, at: day1 + 100),
            message(2, from: me, at: day1 + 200),
            message(3, from: me, at: day1 + 86400 + 100),
        ])
        #expect(items.map(\.id) == [
            "day-\(Int(day1))", "message-1", "message-2",
            "day-\(Int(day1 + 86400))", "message-3",
        ])
    }

    @Test("Messages are grouped by sender and partner avatar is shown at the last one")
    func groups() {
        let result = messages(in: build([
            message(1, from: partner, at: day1 + 1),
            message(2, from: partner, at: day1 + 2),
            message(3, from: me, at: day1 + 3),
            message(4, from: partner, at: day1 + 4),
        ]))
        #expect(result.map(\.isFirstInGroup) == [true, false, true, true])
        #expect(result.map(\.isLastInGroup) == [false, true, true, true])
        #expect(result.map { $0.avatarUrl != nil } == [false, true, false, true])
        #expect(result.map(\.isMine) == [false, false, true, false])
    }

    @Test("Own messages among the last unread ones are sent, others are read")
    func statuses() {
        let result = messages(in: build([
            message(1, from: me, at: day1 + 1),
            message(2, from: partner, at: day1 + 2),
            message(3, from: me, at: day1 + 3),
            message(4, from: me, at: day1 + 4),
        ], unread: 2))
        #expect(result.map(\.status) == [.read, .none, .sent, .sent])
    }

    @Test("Loading row goes first while older messages are loading")
    func loadingRow() {
        let items = build([message(1, from: me, at: day1)], isLoadingOlder: true)
        #expect(items.first?.id == QMSChatItem.loadingOlder.id)
    }

    @Test("Outgoing messages go last with their state and join the own group")
    func outgoing() {
        let sending = QMSOutgoingMessage(
            id: UUID(), text: "new", attachments: [], date: Date(timeIntervalSince1970: day1 + 10), state: .sending
        )
        let failed = QMSOutgoingMessage(
            id: UUID(), text: "", attachments: [.init(id: 5, name: "a.jpg")],
            date: Date(timeIntervalSince1970: day1 + 11), state: .failed
        )
        let items = build([message(1, from: me, at: day1 + 1)], outgoing: [sending, failed])

        #expect(items.map(\.id) == [
            "day-\(Int(day1))", "message-1",
            "outgoing-\(sending.id.uuidString)", "outgoing-\(failed.id.uuidString)",
        ])
        let result = messages(in: items)
        #expect(result.map(\.status) == [.read, .sending, .failed])
        #expect(result.map(\.outgoingId) == [nil, sending.id, failed.id])
        #expect(result.map(\.isLastInGroup) == [false, false, true])
        #expect(result.last?.plainText == "[attachment=a.jpg,5]")
    }

    @Test("Empty dialog has no rows")
    func empty() {
        #expect(build([]).isEmpty)
    }
}

@Suite("QMS message renderer")
struct QMSMessageRendererTests {

    @Test("Text is rendered once per message text")
    func cache() {
        var renders = 0
        let renderer = QMSMessageRenderer { text in
            renders += 1
            return AttributedString(text)
        }
        let original = QMSMessage(id: 1, senderId: 1, date: .now, text: "a", attachments: [])
        let edited = QMSMessage(id: 1, senderId: 1, date: .now, text: "b", attachments: [])

        _ = renderer.render(id: original.id, text: original.text)
        _ = renderer.render(id: original.id, text: original.text)
        #expect(renders == 1)

        #expect(String(renderer.render(id: edited.id, text: edited.text).characters) == "b")
        #expect(renders == 2)
    }

    @Test("Links are underlined")
    func links() {
        let renderer = QMSMessageRenderer { _ in
            var text = AttributedString("link")
            text.link = URL(string: "https://4pda.to")
            return text
        }
        let rendered = renderer.render(id: 1, text: "")
        #expect(rendered.runs.first?.underlineStyle == .single)
    }
}

//
//  QMSChatItemsBuilderTests.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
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
            render: { QMSRenderedText(text: AttributedString($0.text), nodes: nil) }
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
        #expect(result.last?.plainText == "")
        #expect(result.last?.files.map(\.name) == ["a.jpg"])
        #expect(result.last?.files.first?.size == nil)
    }

    @Test("Images are shown in full, files as cards, inline attachments stay in text")
    func images() {
        func attachment(_ id: Int, _ type: Models.Attachment.AttachmentType, metadata: Bool = true) -> Models.Attachment {
            Models.Attachment(
                id: id, type: type, name: "f\(id)", size: 1,
                metadata: metadata ? .init(width: 800, height: 600, url: URL(string: "https://4pda.to/\(id).jpg")!) : nil,
                downloadCount: nil
            )
        }
        let message = QMSMessage(
            id: 1, senderId: partner, date: Date(timeIntervalSince1970: day1),
            text: #"[attachment="3:f3"]"#,
            attachments: [attachment(1, .image), attachment(2, .file, metadata: false), attachment(3, .image)]
        )
        let result = messages(in: build([message]))
        #expect(result.first?.images.map(\.id) == [1])
        #expect(result.first?.images.first?.width == 800)
        #expect(result.first?.files.map(\.id) == [2])
        #expect(result.first?.files.first?.url?.absoluteString == "https://4pda.to/forum/dl/post/2/f2")
    }

    @Test("Empty dialog has no rows")
    func empty() {
        #expect(build([]).isEmpty)
    }
}

@Suite("QMS message renderer")
struct QMSMessageRendererTests {
    
    private func input(_ text: String, id: Int = 1) -> QMSRenderInput {
        QMSRenderInput(id: id, text: text, inlineAttachments: [])
    }
    
    @Test("Message is rendered once per input")
    func cache() {
        var renders = 0
        let renderer = QMSMessageRenderer(
            renderText: { text in
                renders += 1
                return AttributedString(text)
            },
            buildNodes: { text, _ in [.text(AttributedString(text))] }
        )
        _ = renderer.render(input("a"))
        _ = renderer.render(input("a"))
        #expect(renders == 1)
        
        #expect(String(renderer.render(input("b")).text.characters) == "b")
        #expect(renders == 2)
    }
    
    @Test("Links are underlined")
    func links() {
        let renderer = QMSMessageRenderer(
            renderText: { _ in
                var text = AttributedString("link")
                text.link = URL(string: "https://4pda.to")
                return text
            },
            buildNodes: { _, _ in [] }
        )
        #expect(renderer.render(input("")).text.runs.first?.underlineStyle == .single)
    }
    
    @Test("Plain formatted text uses the fast path")
    func plainText() {
        let renderer = QMSMessageRenderer()
        #expect(renderer.render(input("[b]bold[/b] text")).nodes == nil)
    }
    
    @Test("Quote and code become blocks")
    func blocks() throws {
        let renderer = QMSMessageRenderer()
        let rendered = renderer.render(input("[quote]Quote[/quote]\n[code]print(1)[/code]"))
        let nodes = try #require(rendered.nodes)
        #expect(nodes.contains { if case .quote = $0 { true } else { false } })
        #expect(nodes.contains { if case .code = $0 { true } else { false } })
    }
    
    @Test("Inline attachment ids are found in text")
    func inlineAttachments() {
        let message = QMSMessage(
            id: 1, senderId: 1, date: .now,
            text: #"see [attachment="12:pic.jpg"] and [attachment=&quot;13:a.zip&quot;]"#,
            attachments: []
        )
        #expect(message.inlineAttachmentIds == [12, 13])
    }
}

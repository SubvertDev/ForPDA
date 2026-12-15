//
//  QMSStoreTests.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import ConcurrencyExtras
import Foundation
import Models
import Testing

@testable import QMSClient

// MARK: - Helpers

private func message(_ id: Int, date: TimeInterval? = nil) -> QMSMessage {
    QMSMessage(id: id, senderId: 1, date: Date(timeIntervalSince1970: date ?? TimeInterval(id)), text: "\(id)", attachments: [])
}

private func chat(id: Int = 7, total: Int, messages: [Int]) -> QMSChat {
    QMSChat(
        id: id, creationDate: .distantPast, lastMessageDate: .distantPast, name: "Dialog",
        partnerId: 42, partnerName: "Partner", flag: 0, avatarUrl: nil, unknownId1: 0,
        totalCount: total, unknownId2: 0, lastMessageId: messages.max() ?? 0, unreadCount: 0,
        messages: messages.map { message($0) }
    )
}

/// Request made by the store: last message id and offset
private struct Request: Equatable {
    let lastMessageId: Int
    let offset: Int
}

// MARK: - Merge

@Suite("QMS dialog merge")
struct QMSDialogMergeTests {

    @Test("Latest page is merged by id and sorted")
    func latest() {
        let result = QMSDialogMerge.merge(
            existing: [1, 2, 3].map { message($0) },
            page: [3, 4, 2].map { message($0) },
            kind: .latest,
            pageSize: 30
        )
        #expect(result.messages.map(\.id) == [1, 2, 3, 4])
        #expect(result.newCount == 1)
    }

    @Test("Updated message replaces the known one")
    func update() {
        var edited = message(2)
        edited = QMSMessage(id: 2, senderId: 1, date: edited.date, text: "edited", attachments: [])
        let result = QMSDialogMerge.merge(existing: [1, 2].map { message($0) }, page: [edited], kind: .latest, pageSize: 30)
        #expect(result.messages.map(\.text) == ["1", "edited"])
        #expect(result.newCount == 0)
    }

    @Test("Full latest page after a gap drops known messages")
    func gap() {
        let result = QMSDialogMerge.merge(
            existing: [1, 2].map { message($0) },
            page: [10, 11, 12].map { message($0) },
            kind: .latest,
            pageSize: 3
        )
        #expect(result.messages.map(\.id) == [10, 11, 12])
    }

    @Test("Not full latest page keeps known messages")
    func noGap() {
        let result = QMSDialogMerge.merge(
            existing: [1, 2].map { message($0) },
            page: [10, 11].map { message($0) },
            kind: .latest,
            pageSize: 3
        )
        #expect(result.messages.map(\.id) == [1, 2, 10, 11])
    }

    @Test("Older page is prepended")
    func older() {
        let result = QMSDialogMerge.merge(
            existing: [10, 11].map { message($0) },
            page: [7, 8, 9].map { message($0) },
            kind: .older,
            pageSize: 3
        )
        #expect(result.messages.map(\.id) == [7, 8, 9, 10, 11])
        #expect(result.newCount == 3)
    }
}

// MARK: - Store

@Suite("QMS store")
struct QMSStoreTests {

    @Test("Sync publishes merged snapshot and caches it")
    func sync() async throws {
        let cache = QMSDialogCache.inMemory
        let store = QMSStore(loadChat: { id, _, _ in chat(id: id, total: 2, messages: [1, 2]) }, cache: cache)

        let stream = await store.observe(dialogId: 7)
        try await store.sync(dialogId: 7)

        var iterator = stream.makeAsyncIterator()
        let snapshot = try #require(await iterator.next())
        #expect(snapshot.chat.messages.map(\.id) == [1, 2])
        #expect(snapshot.hasMoreOlder == false)
        #expect(await cache.load(7) == snapshot)
    }

    @Test("Cached snapshot is shown before network")
    func cachedFirst() async throws {
        let cache = QMSDialogCache.inMemory
        let cached = QMSDialogSnapshot(chat: chat(total: 5, messages: [1, 2]), hasMoreOlder: true)
        await cache.save(cached)
        let store = QMSStore(loadChat: { _, _, _ in throw CancellationError() }, cache: cache)

        var iterator = await store.observe(dialogId: 7).makeAsyncIterator()
        #expect(await iterator.next() == cached)
    }

    @Test("Syncs during a running sync are coalesced into one extra request")
    func coalescing() async throws {
        let requests = LockIsolated(0)
        let (gate, gateContinuation) = AsyncStream.makeStream(of: Void.self)

        let store = QMSStore(
            loadChat: { id, _, _ in
                let number = requests.withValue { $0 += 1; return $0 }
                if number == 1 {
                    // Hold the first request until other syncs are queued
                    for await _ in gate { break }
                }
                return chat(id: id, total: 1, messages: [number])
            },
            cache: .inMemory
        )

        let first = Task { try await store.sync(dialogId: 7) }
        while requests.value == 0 { await Task.yield() }

        let others = (0..<5).map { _ in Task { try await store.sync(dialogId: 7) } }
        // Let all of them reach the store before releasing the first request
        for _ in 0..<200 { await Task.yield() }
        gateContinuation.yield()

        try await first.value
        for task in others { try await task.value }

        #expect(requests.value == 2)
        #expect(await store.snapshot(dialogId: 7)?.chat.messages.map(\.id) == [1, 2])
    }

    @Test("Older page uses the oldest known message and stops when nothing new")
    func loadOlder() async throws {
        let requests = LockIsolated<[Request]>([])
        let store = QMSStore(
            loadChat: { id, lastMessageId, offset in
                requests.withValue { $0.append(Request(lastMessageId: lastMessageId, offset: offset)) }
                switch lastMessageId {
                case 0:  return chat(id: id, total: 10, messages: [5, 6])
                case 5:  return chat(id: id, total: 10, messages: [3, 4])
                default: return chat(id: id, total: 10, messages: [3])
                }
            },
            cache: .inMemory,
            pageSize: 2
        )

        try await store.sync(dialogId: 7)
        try await store.loadOlder(dialogId: 7)
        #expect(await store.snapshot(dialogId: 7)?.chat.messages.map(\.id) == [3, 4, 5, 6])
        #expect(await store.snapshot(dialogId: 7)?.hasMoreOlder == true)

        try await store.loadOlder(dialogId: 7)
        #expect(await store.snapshot(dialogId: 7)?.hasMoreOlder == false)

        // No more requests once there is nothing older
        try await store.loadOlder(dialogId: 7)

        #expect(requests.value == [
            Request(lastMessageId: 0, offset: -2),
            Request(lastMessageId: 5, offset: -2),
            Request(lastMessageId: 3, offset: -2),
        ])
    }

    @Test("Failed sync throws and keeps the store usable")
    func failure() async throws {
        let shouldFail = LockIsolated(true)
        let store = QMSStore(
            loadChat: { id, _, _ in
                if shouldFail.value { throw URLError(.notConnectedToInternet) }
                return chat(id: id, total: 1, messages: [1])
            },
            cache: .inMemory
        )

        await #expect(throws: URLError.self) { try await store.sync(dialogId: 7) }

        shouldFail.setValue(false)
        try await store.sync(dialogId: 7)
        #expect(await store.snapshot(dialogId: 7)?.chat.messages.map(\.id) == [1])
    }

    @Test("Remove all drops memory and cache")
    func removeAll() async throws {
        let cache = QMSDialogCache.inMemory
        let store = QMSStore(loadChat: { id, _, _ in chat(id: id, total: 1, messages: [1]) }, cache: cache)
        try await store.sync(dialogId: 7)

        await store.removeAll()

        #expect(await store.snapshot(dialogId: 7) == nil)
        #expect(await cache.load(7) == nil)
    }
}

// MARK: - File cache

@Suite("QMS dialog file cache")
struct QMSDialogFileCacheTests {

    let root = URL.temporaryDirectory.appending(path: "QMSCacheTests-\(UUID().uuidString)")

    @Test("Snapshots are stored per user and trimmed")
    func roundTrip() async throws {
        let userId = LockIsolated<Int?>(1)
        let cache = QMSDialogCache.files(root: root, userId: { userId.value })
        defer { try? FileManager.default.removeItem(at: root) }

        let count = QMSDialogCache.maxStoredMessages + 10
        let snapshot = QMSDialogSnapshot(chat: chat(total: count, messages: Array(1...count)), hasMoreOlder: false)
        await cache.save(snapshot)

        let loaded = try #require(await cache.load(7))
        #expect(loaded.chat.messages.count == QMSDialogCache.maxStoredMessages)
        #expect(loaded.chat.messages.last?.id == count)
        #expect(loaded.hasMoreOlder == true)

        userId.setValue(2)
        #expect(await cache.load(7) == nil)

        userId.setValue(nil)
        #expect(await cache.load(7) == nil)

        userId.setValue(1)
        await cache.removeAll()
        #expect(await cache.load(7) == nil)
    }

    @Test("Broken file is ignored")
    func brokenFile() async throws {
        let cache = QMSDialogCache.files(root: root, userId: { 1 })
        defer { try? FileManager.default.removeItem(at: root) }

        let url = root.appending(path: "1/7.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: url)

        #expect(await cache.load(7) == nil)
    }
}

// MARK: - Outgoing

@Suite("QMS store outgoing messages")
struct QMSStoreOutgoingTests {
    
    private struct SendError: Error {}
    
    /// Server keeps sent messages, latest page returns all of them
    private final class Server: @unchecked Sendable {
        let messages = LockIsolated<[Int]>([1])
        let failSend = LockIsolated(false)
        let sent = LockIsolated<[String]>([])
        
        func load(_ id: Int) -> QMSChat {
            chat(id: id, total: messages.value.count, messages: messages.value)
        }
        
        func send(_ text: String) throws {
            if failSend.value { throw SendError() }
            sent.withValue { $0.append(text) }
            messages.withValue { $0.append(($0.last ?? 0) + 1) }
        }
    }
    
    private func makeStore(_ server: Server, cache: QMSDialogCache = .inMemory) -> QMSStore {
        QMSStore(
            loadChat: { id, _, _ in server.load(id) },
            sendMessage: { _, text, _ in try server.send(text) },
            cache: cache
        )
    }
    
    @Test("Sent message is replaced by the real one after sync")
    func sendSuccess() async throws {
        let server = Server()
        let store = makeStore(server)
        try await store.sync(dialogId: 7)
        
        await store.send(dialogId: 7, text: "hello")
        
        let snapshot = try #require(await store.snapshot(dialogId: 7))
        #expect(snapshot.outgoing.isEmpty)
        #expect(snapshot.chat.messages.map(\.id) == [1, 2])
        #expect(server.sent.value == ["hello"])
    }
    
    @Test("Message is visible while sending")
    func visibleWhileSending() async throws {
        let server = Server()
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let store = QMSStore(
            loadChat: { id, _, _ in server.load(id) },
            sendMessage: { _, text, _ in
                for await _ in gate { break }
                try server.send(text)
            },
            cache: .inMemory
        )
        try await store.sync(dialogId: 7)
        
        let sending = Task { await store.send(dialogId: 7, text: "hello") }
        var outgoing: [QMSOutgoingMessage] = []
        while outgoing.isEmpty {
            await Task.yield()
            outgoing = await store.snapshot(dialogId: 7)?.outgoing ?? []
        }
        #expect(outgoing.map(\.state) == [.sending])
        #expect(outgoing.map(\.text) == ["hello"])
        
        open.yield()
        await sending.value
        #expect(await store.snapshot(dialogId: 7)?.outgoing.isEmpty == true)
    }
    
    @Test("Failed message stays, retry sends it, discard removes it")
    func failureRetryDiscard() async throws {
        let server = Server()
        server.failSend.setValue(true)
        let store = makeStore(server)
        try await store.sync(dialogId: 7)
        
        let first = try #require(await store.send(dialogId: 7, text: "first"))
        let second = try #require(await store.send(dialogId: 7, text: "second"))
        #expect(await store.snapshot(dialogId: 7)?.outgoing.map(\.state) == [.failed, .failed])
        
        server.failSend.setValue(false)
        await store.retry(dialogId: 7, messageId: first)
        #expect(await store.snapshot(dialogId: 7)?.outgoing.map(\.id) == [second])
        #expect(server.sent.value == ["first"])
        
        await store.discard(dialogId: 7, messageId: second)
        #expect(await store.snapshot(dialogId: 7)?.outgoing.isEmpty == true)
        #expect(server.sent.value == ["first"])
    }
    
    @Test("Message interrupted by app termination comes back as failed")
    func restoredAsFailed() async throws {
        let cache = QMSDialogCache.inMemory
        let interrupted = QMSOutgoingMessage(id: UUID(), text: "a", attachments: [], date: .now, state: .sending)
        let accepted = QMSOutgoingMessage(id: UUID(), text: "b", attachments: [], date: .now, state: .sent)
        await cache.save(QMSDialogSnapshot(
            chat: chat(total: 1, messages: [1]),
            hasMoreOlder: false,
            outgoing: [interrupted, accepted]
        ))
        let store = makeStore(Server(), cache: cache)
        
        var iterator = await store.observe(dialogId: 7).makeAsyncIterator()
        let snapshot = try #require(await iterator.next())
        #expect(snapshot.outgoing.map(\.id) == [interrupted.id])
        #expect(snapshot.outgoing.map(\.state) == [.failed])
    }
    
    @Test("Attachments are sent with the message")
    func attachments() async throws {
        let ids = LockIsolated<[Int]>([])
        let store = QMSStore(
            loadChat: { id, _, _ in chat(id: id, total: 1, messages: [1]) },
            sendMessage: { _, _, attachmentIds in ids.setValue(attachmentIds) },
            cache: .inMemory
        )
        try await store.sync(dialogId: 7)
        await store.send(dialogId: 7, text: "", attachments: [.init(id: 5, name: "a.jpg"), .init(id: 6, name: "b.zip")])
        #expect(ids.value == [5, 6])
    }
    
    @Test("Old cache without outgoing messages still loads")
    func oldCacheFormat() throws {
        let old = #"{"chat":{"id":7,"creationDate":0,"lastMessageDate":0,"name":"D","partnerId":1,"partnerName":"P","flag":0,"unknownId1":0,"totalCount":0,"unknownId2":0,"lastMessageId":0,"unreadCount":0,"messages":[]},"hasMoreOlder":false}"#
        let snapshot = try JSONDecoder().decode(QMSDialogSnapshot.self, from: Data(old.utf8))
        #expect(snapshot.outgoing.isEmpty)
    }
}

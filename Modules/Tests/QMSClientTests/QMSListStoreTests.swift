//
//  QMSListStoreTests.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import ConcurrencyExtras
import Foundation
import Models
import Testing

@testable import QMSClient

private func dialog(_ id: Int, date: TimeInterval = 0) -> QMSChatInfo {
    QMSChatInfo(
        id: id, creationDate: .distantPast, lastMessageDate: Date(timeIntervalSince1970: date),
        name: "Dialog \(id)", totalCount: 1, unreadCount: 0, lastMessageId: 0
    )
}

private func user(_ id: Int, chats: [QMSChatInfo] = []) -> QMSUser {
    QMSUser(
        userId: id, name: "User \(id)", flag: 0, avatarUrl: nil,
        lastSeenOnline: .distantPast, lastMessageDate: .distantPast, unreadCount: 0, chats: chats
    )
}

@Suite("QMS list store")
struct QMSListStoreTests {

    @Test("Dialogs of a partner survive a list sync without them")
    func keepsDialogs() async throws {
        let store = QMSListStore(
            loadList: { QMSList(users: [user(1), user(2)]) },
            loadUser: { user($0, chats: [dialog(10, date: 1), dialog(11, date: 2)]) },
            cache: .inMemory
        )
        try await store.sync()
        try await store.loadDialogs(userId: 1)
        try await store.sync()

        let list = try #require(await store.currentList())
        // Newest dialog first
        #expect(list.users.first?.chats.map(\.id) == [11, 10])
        #expect(list.users.last?.chats.isEmpty == true)
    }

    @Test("Cached list is shown before network")
    func cachedFirst() async throws {
        let cache = QMSListCache.inMemory
        await cache.save(QMSList(users: [user(5)]))
        let store = QMSListStore(
            loadList: { throw CancellationError() },
            loadUser: { _ in throw CancellationError() },
            cache: cache
        )
        var iterator = await store.observe().makeAsyncIterator()
        #expect(await iterator.next()?.users.map(\.id) == [5])
    }

    @Test("Syncs during a running sync are coalesced into one extra request")
    func coalescing() async throws {
        let requests = LockIsolated(0)
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let store = QMSListStore(
            loadList: {
                let number = requests.withValue { $0 += 1; return $0 }
                if number == 1 {
                    for await _ in gate { break }
                }
                return QMSList(users: [user(number)])
            },
            loadUser: { user($0) },
            cache: .inMemory
        )

        let first = Task { try await store.sync() }
        while requests.value == 0 { await Task.yield() }
        let others = (0..<5).map { _ in Task { try await store.sync() } }
        for _ in 0..<200 { await Task.yield() }
        open.yield()

        try await first.value
        for task in others { try await task.value }
        #expect(requests.value == 2)
        #expect(await store.currentList()?.users.map(\.id) == [2])
    }

    @Test("Repeated dialog loads of the same partner make one request")
    func userLoadDeduplication() async throws {
        let requests = LockIsolated(0)
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        let store = QMSListStore(
            loadList: { QMSList(users: [user(1)]) },
            loadUser: { id in
                requests.withValue { $0 += 1 }
                for await _ in gate { break }
                return user(id, chats: [dialog(10)])
            },
            cache: .inMemory
        )
        try await store.sync()

        let loads = (0..<3).map { _ in Task { try await store.loadDialogs(userId: 1) } }
        while requests.value == 0 { await Task.yield() }
        for _ in 0..<200 { await Task.yield() }
        open.yield()
        for task in loads { try await task.value }

        #expect(requests.value == 1)
        #expect(await store.currentList()?.users.first?.chats.map(\.id) == [10])
    }

    @Test("List cache is stored per user")
    func fileCache() async throws {
        let root = URL.temporaryDirectory.appending(path: "QMSListCacheTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let userId = LockIsolated<Int?>(1)
        let cache = QMSListCache.file(root: root, userId: { userId.value })

        await cache.save(QMSList(users: [user(3, chats: [dialog(30)])]))
        #expect(await cache.load()?.users.first?.chats.map(\.id) == [30])

        userId.setValue(2)
        #expect(await cache.load() == nil)

        userId.setValue(1)
        await cache.removeAll()
        #expect(await cache.load() == nil)
    }
}

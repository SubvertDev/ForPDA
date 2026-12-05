//
//  QMSListStore.swift
//  QMSClient
//

import ComposableArchitecture
import Foundation
import Models
import PersistenceKeys

/// Single source of truth for the list of QMS partners and their dialogs.
///
/// - Shows cached list instantly and refreshes it in background
/// - Keeps dialogs of a partner when the list response comes without them
/// - Coalesces list syncs and per partner loads
public actor QMSListStore {

    public typealias LoadList = @Sendable () async throws -> QMSList
    public typealias LoadUser = @Sendable (_ id: Int) async throws -> QMSUser

    private let loadList: LoadList
    private let loadUser: LoadUser
    private let cache: QMSListCache

    private var list: QMSList?
    private var observers: [UUID: AsyncStream<QMSList>.Continuation] = [:]

    private var syncTask: Task<Void, any Error>?
    private var isSyncPending = false
    private var userTasks: [Int: Task<Void, any Error>] = [:]

    public init(loadList: @escaping LoadList, loadUser: @escaping LoadUser, cache: QMSListCache) {
        self.loadList = loadList
        self.loadUser = loadUser
        self.cache = cache
    }

    // MARK: - Observe

    /// Stream of the list. Yields known (in memory or cached) list right away.
    public func observe() async -> AsyncStream<QMSList> {
        let (stream, continuation) = AsyncStream.makeStream(of: QMSList.self, bufferingPolicy: .bufferingNewest(1))
        let token = UUID()
        observers[token] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(token) }
        }
        if list == nil, let cached = await cache.load(), list == nil {
            list = cached
        }
        if let list {
            continuation.yield(list)
        }
        return stream
    }

    public func currentList() -> QMSList? {
        list
    }

    // MARK: - Sync

    /// Loads the list. Calls during a running sync lead to at most one extra request.
    public func sync() async throws {
        if let syncTask {
            isSyncPending = true
            try await syncTask.value
            return
        }
        let task = Task { try await self.runSync() }
        syncTask = task
        try await task.value
    }

    private func runSync() async throws {
        defer {
            syncTask = nil
            isSyncPending = false
        }
        repeat {
            isSyncPending = false
            let fresh = try await loadList()
            await publish(merged(fresh))
        } while isSyncPending
    }

    /// Loads dialogs of a partner. Repeated calls while loading wait for the same request.
    public func loadDialogs(userId: Int) async throws {
        if let running = userTasks[userId] {
            try await running.value
            return
        }
        let task = Task {
            defer { self.userTasks[userId] = nil }
            let user = try await self.loadUser(userId)
            await self.apply(user)
        }
        userTasks[userId] = task
        try await task.value
    }

    public func removeAll() async {
        list = nil
        await cache.removeAll()
    }

    // MARK: - Private

    /// List response may come without dialogs of a partner, known ones are kept then
    private func merged(_ fresh: QMSList) -> QMSList {
        guard let list else { return fresh }
        let knownChats = Dictionary(list.users.map { ($0.id, $0.chats) }, uniquingKeysWith: { first, _ in first })
        var result = fresh
        for index in result.users.indices where result.users[index].chats.isEmpty {
            result.users[index].chats = knownChats[result.users[index].id] ?? []
        }
        return result
    }

    private func apply(_ user: QMSUser) async {
        guard var updated = list,
              let index = updated.users.firstIndex(where: { $0.id == user.id }) else { return }
        updated.users[index].chats = user.chats.sorted { $0.lastMessageDate > $1.lastMessageDate }
        await publish(updated)
    }

    private func publish(_ new: QMSList) async {
        guard new != list else { return }
        list = new
        for continuation in observers.values {
            continuation.yield(new)
        }
        await cache.save(new)
    }

    private func removeObserver(_ token: UUID) {
        observers[token] = nil
    }
}

// MARK: - Cache

public struct QMSListCache: Sendable {
    public var load: @Sendable () async -> QMSList?
    public var save: @Sendable (QMSList) async -> Void
    public var removeAll: @Sendable () async -> Void

    public init(
        load: @escaping @Sendable () async -> QMSList?,
        save: @escaping @Sendable (QMSList) async -> Void,
        removeAll: @escaping @Sendable () async -> Void
    ) {
        self.load = load
        self.save = save
        self.removeAll = removeAll
    }

    public static var liveValue: QMSListCache {
        let root = URL.cachesDirectory.appending(path: "QMS", directoryHint: .isDirectory)
        return file(root: root) {
            @Shared(.userSession) var userSession
            return userSession?.userId
        }
    }

    /// Stored next to dialog caches, in the folder of the current user
    static func file(root: URL, userId: @escaping @Sendable () -> Int?) -> QMSListCache {
        let url: @Sendable () -> URL? = {
            userId().map { root.appending(path: "\($0)/list.json", directoryHint: .notDirectory) }
        }
        return QMSListCache(
            load: {
                guard let url = url(), let data = try? Data(contentsOf: url) else { return nil }
                return try? JSONDecoder().decode(QMSList.self, from: data)
            },
            save: { list in
                guard let url = url(), let data = try? JSONEncoder().encode(list) else { return }
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: url, options: .atomic)
            },
            removeAll: {
                guard let url = url() else { return }
                try? FileManager.default.removeItem(at: url)
            }
        )
    }

    public static var inMemory: QMSListCache {
        let storage = LockIsolated<QMSList?>(nil)
        return QMSListCache(
            load: { storage.value },
            save: { storage.setValue($0) },
            removeAll: { storage.setValue(nil) }
        )
    }
}

// MARK: - Dependency

extension QMSListStore: DependencyKey {
    public static var liveValue: QMSListStore {
        @Dependency(\.qmsClient) var qmsClient
        return QMSListStore(
            loadList: { try await qmsClient.loadChatList() },
            loadUser: { try await qmsClient.loadUser(id: $0) },
            cache: .liveValue
        )
    }

    public static var testValue: QMSListStore {
        @Dependency(\.qmsClient) var qmsClient
        return QMSListStore(
            loadList: { try await qmsClient.loadChatList() },
            loadUser: { try await qmsClient.loadUser(id: $0) },
            cache: .inMemory
        )
    }

    public static var previewValue: QMSListStore { testValue }
}

extension DependencyValues {
    public var qmsListStore: QMSListStore {
        get { self[QMSListStore.self] }
        set { self[QMSListStore.self] = newValue }
    }
}

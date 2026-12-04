//
//  QMSStore.swift
//  QMSClient
//

import Dependencies
import Foundation
import Models

/// State of a single dialog as the store knows it.
public struct QMSDialogSnapshot: Equatable, Sendable, Codable {
    /// Dialog info with merged messages sorted from oldest to newest
    public var chat: QMSChat
    /// There are messages older than the oldest loaded one
    public var hasMoreOlder: Bool

    public init(chat: QMSChat, hasMoreOlder: Bool) {
        self.chat = chat
        self.hasMoreOlder = hasMoreOlder
    }
}

/// Single source of truth for QMS dialogs.
///
/// - Shows cached dialog instantly and refreshes it in background
/// - Merges pages by message id instead of replacing everything
/// - Coalesces sync requests: any number of triggers during a running sync
///   (socket events, scene activation, pull to refresh) lead to at most one extra request
public actor QMSStore {

    public typealias LoadChat = @Sendable (_ id: Int, _ lastMessageId: Int, _ offset: Int) async throws -> QMSChat

    private let loadChat: LoadChat
    private let cache: QMSDialogCache
    private let pageSize: Int

    private var snapshots: [Int: QMSDialogSnapshot] = [:]
    private var observers: [Int: [UUID: AsyncStream<QMSDialogSnapshot>.Continuation]] = [:]

    private var syncTasks: [Int: Task<Void, any Error>] = [:]
    private var pendingSync: Set<Int> = []
    private var olderTasks: [Int: Task<Void, any Error>] = [:]

    public init(loadChat: @escaping LoadChat, cache: QMSDialogCache, pageSize: Int = 30) {
        self.loadChat = loadChat
        self.cache = cache
        self.pageSize = pageSize
    }

    // MARK: - Observe

    /// Stream of dialog snapshots. Yields known (in memory or cached) snapshot right away.
    /// Doesn't load anything by itself, call `sync(dialogId:)` for that.
    public func observe(dialogId: Int) async -> AsyncStream<QMSDialogSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: QMSDialogSnapshot.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let token = UUID()
        observers[dialogId, default: [:]][token] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(dialogId: dialogId, token: token) }
        }

        if snapshots[dialogId] == nil, let cached = await cache.load(dialogId) {
            // Could be filled by sync while cache was loading
            if snapshots[dialogId] == nil {
                snapshots[dialogId] = cached
            }
        }
        if let snapshot = snapshots[dialogId] {
            continuation.yield(snapshot)
        }
        return stream
    }

    public func snapshot(dialogId: Int) -> QMSDialogSnapshot? {
        snapshots[dialogId]
    }

    // MARK: - Sync

    /// Loads the newest messages of the dialog and merges them in.
    /// If a sync of this dialog is already running, waits for it and makes sure one more request happens after it.
    public func sync(dialogId: Int) async throws {
        if let running = syncTasks[dialogId] {
            pendingSync.insert(dialogId)
            try await running.value
            return
        }
        let task = Task { try await self.runSync(dialogId: dialogId) }
        syncTasks[dialogId] = task
        try await task.value
    }

    private func runSync(dialogId: Int) async throws {
        // Runs synchronously on exit, so no caller can join a finished task
        defer {
            syncTasks[dialogId] = nil
            pendingSync.remove(dialogId)
        }
        repeat {
            pendingSync.remove(dialogId)
            let chat = try await loadChat(dialogId, 0, -pageSize)
            await apply(chat, kind: .latest)
        } while pendingSync.contains(dialogId)
    }

    // MARK: - Older

    /// Loads a page of messages older than the oldest known one. Repeated calls while loading are ignored.
    public func loadOlder(dialogId: Int) async throws {
        if let running = olderTasks[dialogId] {
            try await running.value
            return
        }
        guard let snapshot = snapshots[dialogId], snapshot.hasMoreOlder,
              let oldestId = snapshot.chat.messages.first?.id else { return }

        let task = Task {
            defer { self.olderTasks[dialogId] = nil }
            let chat = try await self.loadChat(dialogId, oldestId, -self.pageSize)
            await self.apply(chat, kind: .older)
        }
        olderTasks[dialogId] = task
        try await task.value
    }

    // MARK: - Remove

    /// Drops everything, e.g. on logout or cache clearing.
    public func removeAll() async {
        snapshots = [:]
        await cache.removeAll()
    }

    // MARK: - Private

    private func apply(_ chat: QMSChat, kind: QMSDialogMerge.PageKind) async {
        let existing = snapshots[chat.id]
        let merge = QMSDialogMerge.merge(
            existing: existing?.chat.messages ?? [],
            page: chat.messages,
            kind: kind,
            pageSize: pageSize
        )

        let hasMoreOlder: Bool
        if merge.messages.count >= chat.totalCount {
            hasMoreOlder = false
        } else if kind == .older {
            // Server returned nothing new, stop paginating to avoid endless requests
            hasMoreOlder = merge.newCount > 0
        } else {
            hasMoreOlder = true
        }

        var mergedChat = chat
        mergedChat.messages = merge.messages
        let snapshot = QMSDialogSnapshot(chat: mergedChat, hasMoreOlder: hasMoreOlder)
        guard snapshot != existing else { return }

        snapshots[chat.id] = snapshot
        for continuation in observers[chat.id, default: [:]].values {
            continuation.yield(snapshot)
        }
        await cache.save(snapshot)
    }

    private func removeObserver(dialogId: Int, token: UUID) {
        observers[dialogId]?[token] = nil
        if observers[dialogId]?.isEmpty == true {
            observers[dialogId] = nil
        }
    }
}

// MARK: - Dependency

extension QMSStore: DependencyKey {
    public static var liveValue: QMSStore {
        @Dependency(\.qmsClient) var qmsClient
        return QMSStore(
            loadChat: { try await qmsClient.loadChat($0, $1, $2) },
            cache: .liveValue
        )
    }

    public static var testValue: QMSStore {
        @Dependency(\.qmsClient) var qmsClient
        return QMSStore(
            loadChat: { try await qmsClient.loadChat($0, $1, $2) },
            cache: .inMemory
        )
    }

    public static var previewValue: QMSStore { testValue }
}

extension DependencyValues {
    public var qmsStore: QMSStore {
        get { self[QMSStore.self] }
        set { self[QMSStore.self] = newValue }
    }
}

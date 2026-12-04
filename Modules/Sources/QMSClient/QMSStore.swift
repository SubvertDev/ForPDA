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
    /// Messages sent from this device that are not in `chat.messages` yet, oldest first
    public var outgoing: [QMSOutgoingMessage]

    public init(chat: QMSChat, hasMoreOlder: Bool, outgoing: [QMSOutgoingMessage] = []) {
        self.chat = chat
        self.hasMoreOlder = hasMoreOlder
        self.outgoing = outgoing
    }

    private enum CodingKeys: String, CodingKey {
        case chat, hasMoreOlder, outgoing
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        chat = try container.decode(QMSChat.self, forKey: .chat)
        hasMoreOlder = try container.decode(Bool.self, forKey: .hasMoreOlder)
        // Absent in caches written before outgoing messages existed
        outgoing = try container.decodeIfPresent([QMSOutgoingMessage].self, forKey: .outgoing) ?? []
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
    public typealias SendMessage = @Sendable (_ dialogId: Int, _ text: String, _ attachmentIds: [Int]) async throws -> Void

    private let loadChat: LoadChat
    private let sendMessage: SendMessage
    private let cache: QMSDialogCache
    private let pageSize: Int
    private let now: @Sendable () -> Date
    private let makeId: @Sendable () -> UUID

    private var snapshots: [Int: QMSDialogSnapshot] = [:]
    private var observers: [Int: [UUID: AsyncStream<QMSDialogSnapshot>.Continuation]] = [:]

    private var syncTasks: [Int: Task<Void, any Error>] = [:]
    private var pendingSync: Set<Int> = []
    private var olderTasks: [Int: Task<Void, any Error>] = [:]

    public init(
        loadChat: @escaping LoadChat,
        sendMessage: @escaping SendMessage = { _, _, _ in },
        cache: QMSDialogCache,
        pageSize: Int = 30,
        now: @escaping @Sendable () -> Date = { Date() },
        makeId: @escaping @Sendable () -> UUID = { UUID() }
    ) {
        self.loadChat = loadChat
        self.sendMessage = sendMessage
        self.cache = cache
        self.pageSize = pageSize
        self.now = now
        self.makeId = makeId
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

        if snapshots[dialogId] == nil, var cached = await cache.load(dialogId) {
            // App was closed in the middle of sending, it's unknown whether it reached the server,
            // so the user decides to retry or discard
            cached.outgoing = cached.outgoing.compactMap { message in
                switch message.state {
                case .sent: return nil
                case .failed: return message
                case .sending:
                    var message = message
                    message.state = .failed
                    return message
                }
            }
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

    // MARK: - Send

    /// Shows the message in the dialog right away and sends it.
    /// On failure the message stays in the dialog as failed until `retry` or `discard`.
    @discardableResult
    public func send(
        dialogId: Int,
        text: String,
        attachments: [QMSOutgoingMessage.Attachment] = []
    ) async -> UUID? {
        guard snapshots[dialogId] != nil else { return nil }
        let message = QMSOutgoingMessage(
            id: makeId(),
            text: text,
            attachments: attachments,
            date: now(),
            state: .sending
        )
        await updateSnapshot(dialogId) { $0.outgoing.append(message) }
        await deliver(dialogId: dialogId, messageId: message.id)
        return message.id
    }

    public func retry(dialogId: Int, messageId: UUID) async {
        guard outgoingMessage(dialogId: dialogId, id: messageId)?.state == .failed else { return }
        await updateOutgoing(dialogId: dialogId, id: messageId) { $0.state = .sending }
        await deliver(dialogId: dialogId, messageId: messageId)
    }

    public func discard(dialogId: Int, messageId: UUID) async {
        guard outgoingMessage(dialogId: dialogId, id: messageId)?.state == .failed else { return }
        await updateSnapshot(dialogId) { $0.outgoing.removeAll { $0.id == messageId } }
    }

    private func deliver(dialogId: Int, messageId: UUID) async {
        guard let message = outgoingMessage(dialogId: dialogId, id: messageId) else { return }
        do {
            try await sendMessage(dialogId, message.text, message.attachments.map(\.id))
        } catch {
            await updateOutgoing(dialogId: dialogId, id: messageId) { $0.state = .failed }
            return
        }
        await updateOutgoing(dialogId: dialogId, id: messageId) { $0.state = .sent }
        // Brings the real message, which replaces the sent one. If it fails,
        // the next sync will do it, the message is on the server already.
        try? await sync(dialogId: dialogId)
    }

    private func outgoingMessage(dialogId: Int, id: UUID) -> QMSOutgoingMessage? {
        snapshots[dialogId]?.outgoing.first { $0.id == id }
    }

    private func updateOutgoing(dialogId: Int, id: UUID, _ update: (inout QMSOutgoingMessage) -> Void) async {
        await updateSnapshot(dialogId) { snapshot in
            guard let index = snapshot.outgoing.firstIndex(where: { $0.id == id }) else { return }
            update(&snapshot.outgoing[index])
        }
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
        var outgoing = existing?.outgoing ?? []
        if kind == .latest {
            // Latest page contains messages the server accepted before this request
            outgoing.removeAll { $0.state == .sent }
        }
        let snapshot = QMSDialogSnapshot(chat: mergedChat, hasMoreOlder: hasMoreOlder, outgoing: outgoing)
        await publish(snapshot, replacing: existing)
    }

    private func updateSnapshot(_ dialogId: Int, _ update: (inout QMSDialogSnapshot) -> Void) async {
        guard var snapshot = snapshots[dialogId] else { return }
        let existing = snapshot
        update(&snapshot)
        await publish(snapshot, replacing: existing)
    }

    private func publish(_ snapshot: QMSDialogSnapshot, replacing existing: QMSDialogSnapshot?) async {
        guard snapshot != existing else { return }
        snapshots[snapshot.chat.id] = snapshot
        for continuation in observers[snapshot.chat.id, default: [:]].values {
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
            sendMessage: { try await qmsClient.sendMessage($0, $1, $2) },
            cache: .liveValue
        )
    }

    public static var testValue: QMSStore {
        @Dependency(\.qmsClient) var qmsClient
        return QMSStore(
            loadChat: { try await qmsClient.loadChat($0, $1, $2) },
            sendMessage: { try await qmsClient.sendMessage($0, $1, $2) },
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

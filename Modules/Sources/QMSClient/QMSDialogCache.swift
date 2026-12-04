//
//  QMSDialogCache.swift
//  QMSClient
//

import Dependencies
import Foundation
import Models
import PersistenceKeys
import ComposableArchitecture

/// Disk storage of dialog snapshots, one file per dialog in a folder of the current user.
public struct QMSDialogCache: Sendable {
    public var load: @Sendable (_ dialogId: Int) async -> QMSDialogSnapshot?
    public var save: @Sendable (_ snapshot: QMSDialogSnapshot) async -> Void
    public var removeAll: @Sendable () async -> Void

    public init(
        load: @escaping @Sendable (_ dialogId: Int) async -> QMSDialogSnapshot?,
        save: @escaping @Sendable (_ snapshot: QMSDialogSnapshot) async -> Void,
        removeAll: @escaping @Sendable () async -> Void
    ) {
        self.load = load
        self.save = save
        self.removeAll = removeAll
    }
}

extension QMSDialogCache {

    /// How many newest messages of a dialog are kept on disk
    static let maxStoredMessages = 300

    public static var liveValue: QMSDialogCache {
        let root = URL.cachesDirectory.appending(path: "QMS", directoryHint: .isDirectory)
        return files(root: root) {
            @Shared(.userSession) var userSession
            return userSession?.userId
        }
    }

    /// - Parameter userId: current user, nothing is read or written without it
    static func files(root: URL, userId: @escaping @Sendable () -> Int?) -> QMSDialogCache {
        let storage = FileStorage(root: root)
        return QMSDialogCache(
            load: { dialogId in
                guard let userId = userId() else { return nil }
                return await storage.load(userId: userId, dialogId: dialogId)
            },
            save: { snapshot in
                guard let userId = userId() else { return }
                var trimmed = snapshot
                if trimmed.chat.messages.count > maxStoredMessages {
                    trimmed.chat.messages = Array(trimmed.chat.messages.suffix(maxStoredMessages))
                    trimmed.hasMoreOlder = true
                }
                await storage.save(trimmed, userId: userId)
            },
            removeAll: {
                await storage.removeAll()
            }
        )
    }

    public static var inMemory: QMSDialogCache {
        let storage = LockIsolated<[Int: QMSDialogSnapshot]>([:])
        return QMSDialogCache(
            load: { id in storage.value[id] },
            save: { snapshot in storage.withValue { $0[snapshot.chat.id] = snapshot } },
            removeAll: { storage.setValue([:]) }
        )
    }
}

/// Serializes disk access so writes of the same dialog never interleave.
private actor FileStorage {
    let root: URL

    init(root: URL) {
        self.root = root
    }

    func load(userId: Int, dialogId: Int) -> QMSDialogSnapshot? {
        let url = fileURL(userId: userId, dialogId: dialogId)
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let snapshot = try? JSONDecoder().decode(QMSDialogSnapshot.self, from: data) else {
            // Outdated format or broken file, it will be rewritten on next sync
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return snapshot
    }

    func save(_ snapshot: QMSDialogSnapshot, userId: Int) {
        let url = fileURL(userId: userId, dialogId: snapshot.chat.id)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        } catch {
            // Cache is optional, the dialog is loaded from network anyway
        }
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    private func fileURL(userId: Int, dialogId: Int) -> URL {
        root
            .appending(path: String(userId), directoryHint: .isDirectory)
            .appending(path: "\(dialogId).json", directoryHint: .notDirectory)
    }
}

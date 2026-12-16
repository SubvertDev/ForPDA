import Foundation
import Models
import PersistenceKeys
import PDAPI
import ComposableArchitecture

public actor BookmarkService {
    public static let shared = BookmarkService()
    public enum Result: Sendable, Equatable { case current, incomplete }
    private var running: Task<Result, Never>?

    public func refresh() async -> Result {
        let earlier = running
        let job = Task<Result, Never> {
            _ = await earlier?.value
            @Shared(.bookmarkShelf) var shelf
            return await self.exchange($shelf)
        }
        running = job
        return await job.value
    }

    private var lastWrite: ContinuousClock.Instant?

    private func exchange(_ shelf: Shared<BookmarkShelf>) async -> Result {
        @Shared(.userSession) var session
        guard let account = session else { return .current }
        let owner = account.userId
        @Dependency(\.apiClient) var client
        var previous: BookmarkShelf.NoteWrite?
        var sent = Set<UUID>()
        do {
            while session == account {
                let rows = try await client.getBookmarksList()
                guard session == account else { return .incomplete }
                let complete = shelf.withLock { $0.merge(rows, owner: owner) }
                guard complete else { return .incomplete }
                var snapshot = shelf.wrappedValue
                let body: PDAPI.BookmarkRequest
                let old: Bookmark?
                if let folder = snapshot.pendingFolder(owner) {
                    guard !sent.contains(folder.id),
                          let parent = snapshot.parentID(folder.parent, owner: owner),
                          shelf.withLock({ $0.prepareFolder(folder) }) else { return .incomplete }
                    sent.insert(folder.id)
                    snapshot = shelf.wrappedValue
                    old = folder.remote
                    body = .init(parentId: old?.parentId ?? parent, name: folder.name,
                                 number: old?.number ?? 0, format: .folder, isDeleted: folder.removing)
                } else if let part = try snapshot.nextNoteWrite(rows, owner: owner) {
                    guard previous != part else { return .incomplete }
                    previous = part
                    old = part.deleting
                    body = .init(parentId: old?.parentId ?? 0, name: part.name, number: old?.number ?? 0,
                                 format: .url(url: part.url.absoluteString), isDeleted: old != nil)
                } else if let item = snapshot.pending(owner).first {
                    guard !sent.contains(item.id), !item.removing || item.remote != nil,
                          let parent = snapshot.parentID(item.folderID, owner: owner),
                          shelf.withLock({ $0.prepare(item) }) else { return .incomplete }
                    sent.insert(item.id)
                    snapshot = shelf.wrappedValue
                    old = item.remote
                    body = .init(parentId: item.removing ? (old?.parentId ?? parent) : parent,
                                 name: item.name, number: old?.number ?? 0,
                                 format: .url(url: item.url.absoluteString), isDeleted: item.removing)
                } else { return .current }
                // Server modification times have one-second resolution.
                if let lastWrite { try await Task.sleep(until: lastWrite.advanced(by: .seconds(2)), clock: .continuous) }
                guard session == account, shelf.wrappedValue == snapshot
                else { return .incomplete }
                let command: MemberCommand.Bookmarks
                if let old { command = .modify(id: old.id, data: body) }
                else { command = .add(data: body) }
                lastWrite = .now
                let response = try await APIClient.api.send(command)
                guard let values = try JSONSerialization.jsonObject(with: Data(response.utf8)) as? [Any],
                      values.dropFirst().first as? Int == 0 else { return .incomplete }
            }
        } catch { return .incomplete }
        return .incomplete
    }

    public nonisolated static func save(_ url: URL, name: String) {
        @Shared(.userSession) var session
        @Shared(.bookmarkShelf) var shelf
        let owner = session?.userId
        $shelf.withLock { $0.add(url, name: name, owner: owner) }
        if owner != nil { Task { _ = await shared.refresh() } }
    }
}

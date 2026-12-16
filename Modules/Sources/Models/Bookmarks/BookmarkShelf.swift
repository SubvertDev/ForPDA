import Foundation
import CryptoKit

public struct BookmarkShelf: Codable, Equatable, Sendable {
    public struct Entry: Identifiable, Codable, Equatable, Sendable {
        public let id: UUID
        public let owner: Int?
        public var name: String
        public var url: URL
        public fileprivate(set) var folderID: UUID?
        fileprivate var moving: Bool?
        public var note = ""
        // Optional for compatibility with the original on-device shelf.
        fileprivate var revision: UUID?
        fileprivate var syncedParts: [Int]?
        public var localNote: Bool { !note.isEmpty && syncedParts == nil && revision == nil }
        public var remote: Bookmark?
        public var removing = false
        public var submitted = false
        public let date: Date

        public var post: Int? {
            URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems?
                .first(where: { $0.name == "p" })?.value.flatMap(Int.init)
        }
    }

    public struct Folder: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let owner: Int?
        public fileprivate(set) var name: String
        public fileprivate(set) var parent: UUID?
        public fileprivate(set) var remote: Bookmark?
        public fileprivate(set) var removing = false
        fileprivate var submitted = false
    }

    private var directories: [Folder]?
    private var records: [Entry] = []
    public init() {}

    public func folders(_ owner: Int?) -> [Folder] {
        (directories ?? []).filter { $0.owner == owner && !$0.removing }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func canCreate(_ name: String, in parent: UUID?, owner: Int?) -> Bool {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = folders(owner)
        return !title.isEmpty && title.utf8.count <= 255 &&
            (parent == nil || list.contains { $0.id == parent }) &&
            !list.contains { $0.parent == parent && $0.name.caseInsensitiveCompare(title) == .orderedSame }
    }

    public mutating func createFolder(_ name: String, in parent: UUID?, owner: Int?) {
        guard canCreate(name, in: parent, owner: owner) else { return }
        if directories == nil { directories = [] }
        directories?.append(Folder(id: UUID(), owner: owner,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), parent: parent))
    }

    public mutating func move(_ id: UUID, to folder: UUID?, owner: Int?) {
        guard folder == nil || folders(owner).contains(where: { $0.id == folder }),
              let i = records.firstIndex(where: { $0.id == id && $0.owner == owner && !$0.removing }) else { return }
        records[i].folderID = folder
        records[i].moving = owner == nil ? nil : true
    }

    public func isEmpty(_ folder: Folder) -> Bool {
        !(directories ?? []).contains { $0.parent == folder.id } &&
        !records.contains { $0.folderID == folder.id || (folder.remote != nil &&
            $0.owner == folder.owner && $0.remote?.parentId == folder.remote?.id) }
    }

    public mutating func removeFolder(_ id: UUID, owner: Int?) {
        guard let i = directories?.firstIndex(where: { $0.id == id && $0.owner == owner }),
              let folder = directories?[i], isEmpty(folder) else { return }
        if folder.remote == nil && !folder.submitted { directories?.remove(at: i) }
        else { directories?[i].removing = true }
    }

    public func pendingFolder(_ owner: Int) -> Folder? {
        let list = (directories ?? []).filter { $0.owner == owner }
        return list.first { $0.remote == nil && !$0.removing } ?? list.first { $0.removing }
    }

    public mutating func prepareFolder(_ folder: Folder) -> Bool {
        guard let i = directories?.firstIndex(of: folder),
              !folder.removing || (isEmpty(folder) && folder.remote != nil) else { return false }
        directories?[i].submitted = true
        return true
    }

    public func parentID(_ folder: UUID?, owner: Int) -> Int? {
        guard let folder else { return 0 }
        return folders(owner).first { $0.id == folder }?.remote?.id
    }

    private mutating func mergeFolders(_ rows: [Bookmark], owner: Int, deleted: Set<Int>) {
        var list = directories ?? []
        list.removeAll { $0.owner == owner && $0.remote.map { deleted.contains($0.id) } == true }
        var unresolved = rows.filter { $0.format == .folder && !$0.deleted }
        // Parents can appear after their children in the server response.
        let ids = Set(unresolved.map(\.id))
        while !unresolved.isEmpty {
            let count = unresolved.count
            unresolved.removeAll { row in
                let parent = list.first { $0.owner == owner && $0.remote?.id == row.parentId }?.id
                if parent == nil && ids.contains(row.parentId) { return false }
                if let i = list.firstIndex(where: { $0.owner == owner && $0.remote?.id == row.id }) ??
                    list.firstIndex(where: { $0.owner == owner && $0.remote == nil &&
                        $0.parent == parent && $0.name == row.name }) {
                    list[i].remote = row
                    list[i].parent = parent
                    list[i].name = row.name
                } else {
                    list.append(Folder(id: UUID(), owner: owner, name: row.name, parent: parent, remote: row))
                }
                return true
            }
            if unresolved.count == count { break }
        }
        let active = Set(list.filter { $0.owner == owner }.map(\.id))
        for i in list.indices where list[i].owner == owner {
            if let parent = list[i].parent, !active.contains(parent) { list[i].parent = nil }
        }
        if !list.isEmpty || directories != nil { directories = list }
        for i in records.indices where records[i].owner == owner {
            if let id = records[i].folderID, !active.contains(id) {
                records[i].folderID = nil
                records[i].moving = nil
            }
        }
    }

    public func visible(_ owner: Int?, search: String = "") -> [Entry] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return records.filter {
            $0.owner == owner && !$0.removing && (term.isEmpty ||
                [$0.name, $0.note, $0.url.absoluteString].contains { $0.localizedStandardContains(term) })
        }.sorted { $0.date > $1.date }
    }

    public mutating func add(_ url: URL, name: String, owner: Int?) {
        if let i = records.firstIndex(where: { $0.url == url && $0.owner == owner }) {
            records[i].removing = false
            return
        }
        records.append(Entry(id: UUID(), owner: owner, name: name, url: url, date: Date()))
    }

    public mutating func annotate(_ id: UUID, owner: Int?, text: String) {
        guard let i = records.firstIndex(where: { $0.id == id && $0.owner == owner }) else { return }
        records[i].note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if owner != nil { records[i].revision = UUID() }
    }

    public mutating func remove(_ id: UUID, owner: Int?) {
        guard let i = records.firstIndex(where: { $0.id == id && $0.owner == owner }) else { return }
        if records[i].remote == nil && !records[i].submitted { records.remove(at: i) }
        else { records[i].removing = true }
    }

    public func pending(_ owner: Int) -> [Entry] {
        records.filter { $0.owner == owner && ($0.remote == nil || $0.removing || $0.moving == true) }
    }

    public mutating func prepare(_ entry: Entry) -> Bool {
        guard let i = records.firstIndex(where: { $0.id == entry.id }),
              records[i].removing == entry.removing else { return false }
        records[i].submitted = true
        return true
    }

    // Only explicit server deletion events may discard local data.
    public mutating func merge(_ rows: [Bookmark], owner: Int) -> Bool {
        let seen = Set(rows.map(\.id))
        let parts = rows.compactMap(NotePart.init)
        let hidden = Set(parts.map { $0.row.id })
        let deleted = Set(rows.filter(\.deleted).map(\.id))
        mergeFolders(rows, owner: owner, deleted: deleted)
        let list = (directories ?? []).filter { $0.owner == owner }
        var complete = !list.contains { $0.remote.map { !seen.contains($0.id) } == true }
        for row in rows where !hidden.contains(row.id) {
            let index = records.firstIndex { $0.owner == owner && $0.remote?.id == row.id }
            if row.deleted {
                if let index { records.remove(at: index) }
                continue
            }
            guard case let .url(url) = row.format else { continue }
            let folder = list.first { $0.remote?.id == row.parentId }?.id
            let local = index ?? records.firstIndex { $0.owner == owner && $0.remote == nil && $0.url == url }
            if let local {
                if records[local].url != url {
                    records[local].removing = false
                    records[local].note = ""
                    records[local].revision = nil
                    records[local].syncedParts = nil
                }
                if records[local].moving != true {
                    records[local].folderID = folder
                } else if parentID(records[local].folderID, owner: owner) == row.parentId {
                    records[local].moving = nil
                }
                records[local].url = url
                records[local].name = row.name
                records[local].remote = row
                records[local].submitted = false
            } else {
                records.append(Entry(id: UUID(), owner: owner, name: row.name, url: url,
                                     folderID: folder, remote: row, date: row.updatedAt))
            }
        }
        for i in records.indices where records[i].owner == owner {
            guard let id = records[i].remote?.id, seen.contains(id) else { continue }
            let matching = parts.filter { $0.parent == id }
            let known = records[i].syncedParts ?? []
            guard known.allSatisfy(seen.contains) else { complete = false; continue }
            if records[i].removing { continue }
            if let revision = records[i].revision {
                // A local edit wins over a stale response until all writes are verified.
                if matching.isEmpty && records[i].note.isEmpty {
                    records[i].revision = nil
                    records[i].syncedParts = []
                } else if matching.allSatisfy({ $0.version == revision }),
                          let value = NotePart.decode(matching), value == records[i].note {
                    records[i].revision = nil
                    records[i].syncedParts = matching.map { $0.row.id }.sorted()
                }
                continue
            }
            if records[i].localNote { continue }
            if matching.isEmpty {
                if !known.isEmpty && known.allSatisfy(deleted.contains) {
                    records[i].note = ""
                    records[i].syncedParts = []
                }
                continue
            }
            let versions = Dictionary(grouping: matching, by: \.version)
            let valid = versions.values.compactMap { group -> (Bookmark, String, [Int])? in
                guard let text = NotePart.decode(group),
                      let last = group.max(by: { $0.index < $1.index }) else { return nil }
                return (last.row, text, group.map { $0.row.id }.sorted())
            }
            if valid.count != versions.count { complete = false }
            if let latest = valid.max(by: { ($0.0.updatedAt, $0.0.id) < ($1.0.updatedAt, $1.0.id) }) {
                records[i].note = latest.1
                records[i].syncedParts = latest.2
            }
        }
        return complete && !records.contains { item in
            item.owner == owner && item.remote.map { !seen.contains($0.id) } == true
        }
    }

    public struct NoteWrite: Sendable, Equatable {
        public let url: URL
        public let name: String
        public let deleting: Bookmark?
        public init(url: URL, name: String, deleting: Bookmark?) {
            self.url = url
            self.name = name
            self.deleting = deleting
        }
    }

    // Recompute after each server read. Never remove the previous version before
    // all chunks of the replacement have been read back and validated.
    public func nextNoteWrite(_ rows: [Bookmark], owner: Int) throws -> NoteWrite? {
        let parts = rows.compactMap(NotePart.init)
        for item in records where item.owner == owner && (item.removing || item.revision != nil) {
            guard let id = item.remote?.id,
                  rows.contains(where: { $0.id == id && !$0.deleted && $0.format == .url(url: item.url) })
            else { continue }
            let existing = parts.filter { $0.parent == id }
            var obsolete = existing
            if !item.removing, !item.note.isEmpty, let version = item.revision {
                let expected = NotePart.encode(item.note, parent: id, version: version)
                let current = existing.filter { $0.version == version }
                for part in expected {
                    guard let found = rows.first(where: { $0.format == .url(url: part.url) }) else { return part }
                    guard found.name == part.name else { throw NotePart.Invalid.payload }
                }
                guard NotePart.decode(current) == item.note else { throw NotePart.Invalid.payload }
                obsolete.removeAll { $0.version == version }
            }
            if let old = obsolete.first, case let .url(url) = old.row.format {
                return NoteWrite(url: url, name: old.row.name, deleting: old.row)
            }
        }
        return nil
    }
}

// One revision uses unique URLs. Only the bookmark ID and part metadata go in
// the URL. The title is ASCII to avoid 4PDA's HTML substitutions and 255 limit.
private struct NotePart {
    enum Invalid: Error { case payload }
    static let base = "https://4pda.to/forum/index.php?forpda_note_v1="
    static let prefix = "FPN1."
    static let width = 228
    let row: Bookmark
    let parent: Int
    let version: UUID
    let index: Int
    let count: Int

    init?(_ row: Bookmark) {
        guard !row.deleted, case let .url(url) = row.format, url.absoluteString.hasPrefix(Self.base),
              row.name.hasPrefix(Self.prefix) else { return nil }
        let fields = url.absoluteString.dropFirst(Self.base.count).components(separatedBy: ".")
        guard fields.count == 4, let parent = Int(fields[0]), parent > 0,
              let version = UUID(uuidString: fields[1]), let index = Int(fields[2]),
              let count = Int(fields[3]), index >= 0, index < count,
              url == Self.url(parent, version, index, count) else { return nil }
        self.row = row
        self.parent = parent
        self.version = version
        self.index = index
        self.count = count
    }

    static func url(_ parent: Int, _ version: UUID, _ index: Int, _ count: Int) -> URL {
        URL(string: base + "\(parent).\(version.uuidString).\(index).\(count)")!
    }

    static func encode(_ text: String, parent: Int, version: UUID) -> [BookmarkShelf.NoteWrite] {
        let bytes = Data(text.utf8)
        let checked = Data(SHA256.hash(data: bytes)) + bytes
        let payload = Array(checked.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "").utf8)
        let count = (payload.count + width - 1) / width
        return (0..<count).map { index in
            let part = payload[(index * width)..<min(payload.count, (index + 1) * width)]
            return .init(url: url(parent, version, index, count),
                         name: prefix + String(decoding: part, as: UTF8.self), deleting: nil)
        }
    }

    static func decode(_ parts: [NotePart]) -> String? {
        guard !parts.isEmpty else { return nil }
        var encoded = ""
        for (i, part) in parts.sorted(by: { $0.index < $1.index }).enumerated() {
            guard part.index == i, part.count == parts.count else { return nil }
            encoded += part.row.name.dropFirst(prefix.count)
        }
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")), data.count > 32 else { return nil }
        let bytes = data.dropFirst(32)
        guard SHA256.hash(data: bytes).elementsEqual(data.prefix(32)) else { return nil }
        return String(data: bytes, encoding: .utf8)
    }
}

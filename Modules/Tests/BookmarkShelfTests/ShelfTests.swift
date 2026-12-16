import Foundation
import Models
import ParsingClient
import Testing

struct ShelfTests {
    let owner = 7
    let address = URL(string: "https://4pda.to/forum/index.php?showtopic=7&view=findpost&p=42")!
    func parse(_ text: String) throws -> [Bookmark] {
        try BookmarksParser.parse(from: "[1,0,0,0,[\(text)]]")
    }

    @Test func restartAndSystemOnlyResponse() throws {
        var shelf = BookmarkShelf()
        let rows = try parse(#"[18,10,0,0,2,1,"Topic","forum/index.php?showtopic=7&view=findpost&p=42"]"#)
        _ = shelf.merge(rows, owner: owner)
        let entry = try #require(shelf.visible(owner).first)
        #expect(entry.post == 42)
        shelf.annotate(entry.id, owner: owner, text: "My note")
        let data = try JSONEncoder().encode(shelf)
        var restored = try JSONDecoder().decode(BookmarkShelf.self, from: data)
        let system = try parse((1...6).map { "[\($0),0,0,2,0,0,\"System\",\"/\"]" }.joined(separator: ","))
        #expect(system.isEmpty)
        let complete = restored.merge(system, owner: owner)
        #expect(!complete)
        #expect(restored == shelf)
        _ = restored.merge(rows, owner: owner)
        #expect(restored.visible(owner, search: "note").map(\.id) == [entry.id])
        #expect(restored.pending(owner).isEmpty)
    }

    @Test func offlineRetryAndGuestIsolation() throws {
        var shelf = BookmarkShelf()
        shelf.add(address, name: "Guest", owner: nil)
        shelf.add(address, name: "Test", owner: owner)
        shelf.add(address, name: "Test", owner: owner)
        let item = try #require(shelf.pending(owner).first)
        _ = shelf.prepare(item)
        let rows = try parse(#"[18,10,0,0,2,1,"Remote","forum/index.php?showtopic=7&view=findpost&p=42"]"#)
        _ = shelf.merge(rows, owner: owner)
        #expect(shelf.visible(owner).map(\.id) == [item.id])
        #expect(shelf.visible(nil).first?.name == "Guest")
        #expect(shelf.visible(8).isEmpty)
        #expect(shelf.pending(owner).isEmpty)
    }

    @Test func explicitRemovalOnly() throws {
        var shelf = BookmarkShelf()
        let rows = try parse(#"[1,10,0,0,1,1,"A","/a"],[2,10,0,0,2,2,"B","/b"]"#)
        _ = shelf.merge(rows, owner: owner)
        _ = shelf.merge(try parse("[1,11,1,0]"), owner: owner)
        #expect(shelf.visible(owner).map(\.name) == ["B"])
        #expect(throws: (any Error).self) { try parse("[1,0,0,0]") }
    }

    @Test func pendingDeleteSurvivesRejectedSession() throws {
        var shelf = BookmarkShelf()
        let rows = try parse(#"[1,10,0,0,1,1,"A","/a"],[2,10,0,0,2,2,"B","/b"]"#)
        _ = shelf.merge(rows, owner: owner)
        let test = try #require(shelf.visible(owner).first { $0.remote?.id == 2 })
        shelf.remove(test.id, owner: owner)
        let disk = try JSONEncoder().encode(shelf)
        var restored = try JSONDecoder().decode(BookmarkShelf.self, from: disk)
        let complete = restored.merge([], owner: owner)
        #expect(!complete)
        #expect(restored.visible(owner).map(\.name) == ["A"])
        #expect(restored.pending(owner).map(\.id) == [test.id])
        _ = restored.merge(rows, owner: owner)
        #expect(restored.pending(owner).map { $0.remote?.id } == [2])
        _ = restored.merge(try parse(#"[1,11,0,0,1,1,"Renamed","/a"],[2,11,1,0]"#), owner: owner)
        #expect(restored.pending(owner).isEmpty)
        #expect(restored.visible(owner).map(\.name) == ["Renamed"])
    }
}

extension ShelfTests {
    private func serverRow(_ write: BookmarkShelf.NoteWrite, id: Int) -> Bookmark {
        Bookmark(id: id, parentId: 0, name: write.name, number: 0, format: .url(url: write.url),
                 updatedAt: Date(timeIntervalSince1970: Double(id)), deleted: false)
    }

    @Test func multipartRetryAndReadOnSecondDevice() throws {
        let main = try parse(#"[18,10,0,0,2,1,"Topic","/a"]"#)
        var rows = main
        var shelf = BookmarkShelf()
        _ = shelf.merge(rows, owner: owner)
        let item = try #require(shelf.visible(owner).first)
        let text = String(repeating: "Заметка 🦔\nПривет! ", count: 25) + "✓"
        shelf.annotate(item.id, owner: owner, text: text)
        while let part = try shelf.nextNoteWrite(rows, owner: owner) {
            try #require(rows.count < 12)
            #expect(part.name.count <= 255)
            #expect(part.deleting == nil)
            rows.append(serverRow(part, id: 20 + rows.count))
            shelf = try JSONDecoder().decode(BookmarkShelf.self, from: JSONEncoder().encode(shelf))
            _ = shelf.merge(rows, owner: owner)
            #expect(shelf.visible(owner).map(\.note) == [text])
        }
        try #require(rows.count > 2)
        var reader = BookmarkShelf()
        let incomplete = reader.merge(Array(rows.dropLast()), owner: owner)
        #expect(!incomplete)
        #expect(reader.visible(owner).map(\.note) == [""])
        _ = reader.merge(rows.reversed(), owner: owner)
        #expect(reader.visible(owner).map(\.note) == [text])
        #expect(reader.visible(99).isEmpty)
        _ = reader.merge(main, owner: owner)
        #expect(reader.visible(owner).first?.note == text)
        shelf.annotate(item.id, owner: owner, text: "Обновление")
        let update = try #require(try shelf.nextNoteWrite(rows, owner: owner))
        #expect(update.deleting == nil)
        rows.append(serverRow(update, id: 100))
        _ = shelf.merge(rows, owner: owner)
        while let write = try shelf.nextNoteWrite(rows, owner: owner) {
            let removed = try #require(write.deleting)
            try #require(removed.id > 18 && removed.id < 100)
            rows.removeAll { $0.id == removed.id }
            rows += try parse("[\(removed.id),101,1,0]")
            _ = shelf.merge(rows, owner: owner)
        }
        _ = reader.merge(rows, owner: owner)
        #expect(reader.visible(owner).map(\.note) == ["Обновление"])
        shelf.annotate(item.id, owner: owner, text: "")
        let deletion = try #require(try shelf.nextNoteWrite(rows, owner: owner))
        #expect(deletion.deleting?.id == 100)
        rows.removeAll { $0.id == 100 }
        rows += try parse("[100,102,1,0]")
        _ = reader.merge(rows, owner: owner)
        #expect(reader.visible(owner).map(\.note) == [""])
    }

    @Test func corruptPartCannotReplaceCachedText() throws {
        var rows = try parse(#"[18,10,0,0,2,1,"Topic","/a"]"#)
        var shelf = BookmarkShelf()
        _ = shelf.merge(rows, owner: owner)
        let item = try #require(shelf.visible(owner).first)
        shelf.annotate(item.id, owner: owner, text: "Кэш 🦔")
        let write = try #require(try shelf.nextNoteWrite(rows, owner: owner))
        rows.append(serverRow(write, id: 19))
        _ = shelf.merge(rows, owner: owner)
        rows[1] = serverRow(.init(url: write.url, name: String(write.name.dropLast(4)), deleting: nil), id: 19)
        let complete = shelf.merge(rows, owner: owner)
        #expect(!complete)
        #expect(shelf.visible(owner).map(\.note) == ["Кэш 🦔"])
    }
}

extension ShelfTests {
    @Test func legacyNoteRequiresExplicitSave() throws {
        let rows = try parse(#"[18,10,0,0,2,1,"Topic","/a"]"#)
        var shelf = BookmarkShelf()
        _ = shelf.merge(rows, owner: owner)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(shelf)) as? [String: Any])
        var records = try #require(json["records"] as? [[String: Any]])
        records[0]["note"] = "Старая заметка"
        json["records"] = records
        shelf = try JSONDecoder().decode(BookmarkShelf.self, from: JSONSerialization.data(withJSONObject: json))
        _ = shelf.merge(rows, owner: owner)
        let item = try #require(shelf.visible(owner).first)
        #expect(item.localNote)
        #expect(try shelf.nextNoteWrite(rows, owner: owner) == nil)
        shelf.annotate(item.id, owner: owner, text: item.note)
        #expect(try shelf.nextNoteWrite(rows, owner: owner) != nil)
        #expect(try shelf.nextNoteWrite(rows, owner: owner + 1) == nil)
    }

    @Test func removingBookmarkDeletesItsOwnPartsFirst() throws {
        var rows = try parse(#"[18,10,0,0,2,1,"Topic","/a"],[19,10,0,0,2,2,"Other","/b"]"#)
        var shelf = BookmarkShelf()
        _ = shelf.merge(rows, owner: owner)
        let item = try #require(shelf.visible(owner).first { $0.remote?.id == 18 })
        shelf.annotate(item.id, owner: owner, text: "Удалить")
        let part = try #require(try shelf.nextNoteWrite(rows, owner: owner))
        rows.append(serverRow(part, id: 20))
        _ = shelf.merge(rows, owner: owner)
        shelf.remove(item.id, owner: owner)
        let deletion = try #require(try shelf.nextNoteWrite(rows, owner: owner))
        #expect(deletion.deleting?.id == 20)
        rows.removeLast()
        rows += try parse("[20,21,1,0]")
        _ = shelf.merge(rows, owner: owner)
        #expect(try shelf.nextNoteWrite(rows, owner: owner) == nil)
        #expect(shelf.pending(owner).map { $0.remote?.id } == [18])
        #expect(shelf.visible(owner).map(\.name) == ["Other"])
    }
}

extension ShelfTests {
    @Test func folderHierarchyAndOfflineMove() throws {
        var shelf = BookmarkShelf()
        let root = try parse(#"[1,10,0,1,0,1,"Root"]"#)
        let child = try parse(#"[2,10,0,1,1,1,"Child",""]"#)
        let link = try parse(#"[3,10,0,0,0,1,"Topic","/a"]"#)
        _ = shelf.merge(child + link + root, owner: owner)
        let folder = try #require(shelf.folders(owner).first { $0.name == "Child" })
        let first = try #require(shelf.folders(owner).first { $0.name == "Root" })
        #expect(folder.parent == first.id)
        #expect(!shelf.isEmpty(first))
        #expect(shelf.folders(nil).isEmpty)
        let item = try #require(shelf.visible(owner).first)
        shelf.annotate(item.id, owner: owner, text: "Сохранить")
        shelf.move(item.id, to: folder.id, owner: owner)
        shelf.removeFolder(folder.id, owner: owner)
        #expect(shelf.folders(owner).count == 2)
        shelf = try JSONDecoder().decode(BookmarkShelf.self, from: JSONEncoder().encode(shelf))
        _ = shelf.merge(child + link + root, owner: owner)
        #expect(shelf.pending(owner).first?.folderID == folder.id)
        let moved = try parse(#"[3,11,0,0,2,1,"Topic","/a"]"#)
        _ = shelf.merge(child + moved + root, owner: owner)
        #expect(shelf.pending(owner).isEmpty)
        #expect(shelf.visible(owner).first?.note == "Сохранить")
        shelf.move(item.id, to: nil, owner: owner)
        _ = shelf.merge(child + link + root, owner: owner)
        #expect(shelf.isEmpty(folder))
        shelf.removeFolder(folder.id, owner: owner)
        #expect(shelf.pendingFolder(owner)?.removing == true)
        _ = shelf.merge(root + link + (try parse("[2,12,1,1]")), owner: owner)
        #expect(shelf.pendingFolder(owner) == nil)
        #expect(shelf.visible(owner).first?.id == item.id)
    }

    @Test func folderCreationAndGuestIsolation() throws {
        var shelf = BookmarkShelf()
        shelf.createFolder("  ", in: nil, owner: owner)
        shelf.createFolder(" Работа ", in: nil, owner: owner)
        shelf.createFolder("работа", in: nil, owner: owner)
        let folder = try #require(shelf.pendingFolder(owner))
        #expect(shelf.folders(owner).count == 1)
        shelf.createFolder("Планы", in: folder.id, owner: owner)
        _ = shelf.merge(try parse(#"[18,10,0,1,0,0,"Работа"]"#), owner: owner)
        #expect(shelf.parentID(folder.id, owner: owner) == 18)
        #expect(shelf.pendingFolder(owner)?.name == "Планы")
        shelf.createFolder("Работа", in: nil, owner: nil)
        shelf.add(address, name: "Guest", owner: nil)
        let guest = try #require(shelf.visible(nil).first)
        shelf.move(guest.id, to: folder.id, owner: nil)
        #expect(shelf.visible(nil).first?.folderID == nil)
        let local = try #require(shelf.folders(nil).first)
        shelf.move(guest.id, to: local.id, owner: nil)
        #expect(shelf.visible(nil).first?.folderID == local.id)
    }
}

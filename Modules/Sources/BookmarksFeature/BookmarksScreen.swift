import SwiftUI
import ComposableArchitecture
import Models
import APIClient

public struct BookmarksScreen: View {
    public let store: StoreOf<BookmarksFeature>
    @State private var query = ""
    @State private var editing: BookmarkShelf.Entry?
    @State private var removing: BookmarkShelf.Entry?
    @State private var current: UUID?
    @State private var creating = false
    @State private var folderName = ""
    @State private var moving: BookmarkShelf.Entry?
    @State private var deleting: BookmarkShelf.Folder?
    @State private var draft = ""

    public init(store: StoreOf<BookmarksFeature>) { self.store = store }

    private func path(_ folder: BookmarkShelf.Folder, _ folders: [BookmarkShelf.Folder]) -> String {
        var names = [folder.name]
        var parent = folder.parent
        while let next = folders.first(where: { $0.id == parent }), names.count < folders.count {
            names.insert(next.name, at: 0)
            parent = next.parent
        }
        return names.joined(separator: " / ")
    }

    public var body: some View {
        WithPerceptionTracking {
            let owner = store.session?.userId
            let folders = store.shelf.folders(owner)
            let selected = folders.first { $0.id == current }
            let children = folders.filter { $0.parent == selected?.id }
            let rows = store.shelf.visible(owner, search: query).filter {
                !query.isEmpty || $0.folderID == selected?.id
            }
            List {
                Section {
                    if query.isEmpty {
                        ForEach(children) { folder in
                            Button { current = folder.id } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "folder").frame(width: 22)
                                    Text(folder.name).font(.body).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical, 5).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(allowsFullSwipe: false) {
                                if store.shelf.isEmpty(folder) {
                                    Button(role: .destructive) { deleting = folder } label: { Image(systemName: "trash") }
                                }
                            }
                        }
                    }
                    if rows.isEmpty && (!query.isEmpty || children.isEmpty) && (!query.isEmpty || owner == nil || store.online == .current) {
                        Text(query.isEmpty ? "No bookmarks" : "No results", bundle: .module)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rows) { item in
                        Button { store.send(.open(item.url)) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: item.post == nil ? "bookmark" : "text.bubble")
                                    .foregroundStyle(Color.accentColor).frame(width: 22)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.name).font(.body).foregroundStyle(.primary)
                                    if !item.note.isEmpty { Text(item.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                                    if owner != nil && item.localNote {
                                        Text("Save again to sync this note", bundle: .module).font(.caption)
                                    }
                                    HStack {
                                        Text(item.post.map { "#" + String($0) } ?? item.url.host ?? "")
                                        Spacer()
                                        Text(item.date, style: .date)
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 5).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { draft = item.note; editing = item } label: {
                                Label { Text("Note", bundle: .module) } icon: { Image(systemName: "square.and.pencil") }
                            }
                            if !folders.isEmpty {
                                Button { moving = item } label: {
                                    Label { Text("Move to folder", bundle: .module) } icon: { Image(systemName: "folder") }
                                }
                            }
                            ShareLink(item: item.url)
                        }
                        .swipeActions(allowsFullSwipe: false) {
                            Button(role: .destructive) { removing = item } label: { Image(systemName: "trash") }
                        }
                    }
                } header: {
                    if owner == nil { Text("Only on this device", bundle: .module) }
                    else if store.online == .incomplete {
                        Button { store.send(.refresh) } label: { Text("Sync incomplete. Retry", bundle: .module) }
                    } else if store.online == nil { ProgressView() }
                    else { Text("Synced with 4PDA", bundle: .module) }
                }.textCase(nil)
            }
            .listStyle(.plain)
            .navigationTitle(selected.map { Text(verbatim: $0.name) } ?? Text("Bookmarks", bundle: .module))
            .toolbar {
                if let selected {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button { current = selected.parent; query = "" } label: {
                            Image(systemName: "chevron.left")
                        }.accessibilityLabel(Text("Back", bundle: .module))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { folderName = ""; creating = true } label: {
                        Image(systemName: "folder.badge.plus")
                    }.accessibilityLabel(Text("New folder", bundle: .module))
                }
            }
            .alert(Text("New folder", bundle: .module), isPresented: $creating) {
                TextField(text: $folderName) { Text("Folder name", bundle: .module) }
                Button { store.send(.createFolder(folderName, selected?.id)); query = "" } label: {
                    Text("Create", bundle: .module)
                }.disabled(!store.shelf.canCreate(folderName, in: selected?.id, owner: owner))
                Button(role: .cancel) {} label: { Text("Cancel", bundle: .module) }
            }
            .alert(Text("Delete empty folder?", bundle: .module), isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), presenting: deleting) { folder in
                Button(role: .destructive) { store.send(.removeFolder(folder.id)) } label: { Text("Remove", bundle: .module) }
                Button(role: .cancel) {} label: { Text("Cancel", bundle: .module) }
            } message: { folder in Text(folder.name) }
            .sheet(item: $moving) { item in
                NavigationStack {
                    List {
                        Button { store.send(.move(item.id, nil)); moving = nil } label: {
                            Label { Text("No folder", bundle: .module) } icon: { Image(systemName: "tray") }
                        }.disabled(item.folderID == nil)
                        ForEach(folders) { folder in
                            Button { store.send(.move(item.id, folder.id)); moving = nil } label: {
                                Label(path(folder, folders), systemImage: "folder")
                            }.disabled(item.folderID == folder.id)
                        }
                    }
                    .navigationTitle(Text("Move to folder", bundle: .module))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { moving = nil } label: { Text("Cancel", bundle: .module) }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: Text("Title, link or note", bundle: .module))
            .task(id: owner) { await store.send(.refresh).finish() }
            .refreshable { await store.send(.refresh).finish() }
            .alert(Text("Remove bookmark and note?", bundle: .module), isPresented: Binding(
                get: { removing != nil }, set: { if !$0 { removing = nil } }
            ), presenting: removing) { item in
                Button(role: .destructive) { store.send(.remove(item.id)) } label: { Text("Remove", bundle: .module) }
                Button(role: .cancel) {} label: { Text("Cancel", bundle: .module) }
            } message: { item in
                if item.owner != nil { Text("The bookmark will also be removed from 4PDA.", bundle: .module) }
            }
            .sheet(item: $editing) { item in
                NavigationStack {
                    Form { Section { TextEditor(text: $draft).frame(minHeight: 140) } header: { Text(item.name) } footer: {
                        if item.owner != nil {
                            Text("Saving syncs the note to 4PDA as unencrypted bookmarks.", bundle: .module)
                        }
                    } }
                        .navigationTitle(Text("Note", bundle: .module))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button { editing = nil } label: { Text("Cancel", bundle: .module) }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button { store.send(.note(item.id, draft)); editing = nil } label: { Text("Save", bundle: .module) }
                            }
                        }
                }
            }
        }
    }
}

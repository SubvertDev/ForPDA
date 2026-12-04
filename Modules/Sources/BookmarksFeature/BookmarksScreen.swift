//
//  BookmarksScreen.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 14.09.2024.
//

import SwiftUI
import ComposableArchitecture
import SFSafeSymbols
import SharedUI
import Models

@ViewAction(for: BookmarksFeature.self)
public struct BookmarksScreen: View {

    // MARK: - Properties

    @Perception.Bindable public var store: StoreOf<BookmarksFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors

    // MARK: - Init

    public init(store: StoreOf<BookmarksFeature>) {
        self.store = store
    }

    // MARK: - Body

    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()

                if !store.isUserAuthorized {
                    GenericView(
                        systemSymbol: .bookmark,
                        title: LocalizedStringResource("Log in to see bookmarks", bundle: .module),
                        description: LocalizedStringResource("Bookmarks are synced with your 4PDA account", bundle: .module)
                    )
                    .padding(.horizontal, 55)
                } else if store.hasError {
                    GenericView.GenericError {
                        send(.retryButtonTapped)
                    }
                    .padding(.horizontal, 55)
                } else if store.shouldShowEmptyState {
                    GenericView(
                        systemSymbol: .bookmark,
                        title: LocalizedStringResource("No bookmarks", bundle: .module),
                        description: LocalizedStringResource("Tap “Add To Bookmarks” in topic, forum or article menu, to save it here", bundle: .module)
                    )
                    .padding(.horizontal, 55)
                } else if !store.isLoading {
                    List {
                        Section {
                            ForEach(store.bookmarks, id: \.id) { bookmark in
                                BookmarkRow(bookmark)
                            }
                        }
                        .listRowBackground(backgroundColors.tertiary)
                    }
                    .scrollContentBackground(.hidden)
                    .refreshable {
                        await send(.onRefresh).finish()
                    }
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .animation(.default, value: store.bookmarks)
            .navigationTitle(navigationTitle)
            ._toolbarTitleDisplayMode(store.folderName == nil ? .large : .inline)
            .toolbar {
                if store.isUserAuthorized {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            send(.createFolderButtonTapped)
                        } label: {
                            Image(systemSymbol: .folderBadgePlus)
                        }
                        .accessibilityLabel(Text("New Folder", bundle: .module))
                    }
                }
            }
            .alert(
                item: $store.destination.createFolder,
                title: { _ in Text("New Folder", bundle: .module) }
            ) { _ in
                NameInput(confirmTitle: LocalizedStringResource("Create", bundle: .module)) {
                    send(.createFolderConfirmed)
                }
            }
            .alert(
                item: $store.destination.rename,
                title: { bookmark in
                    bookmark.isFolder ? Text("Rename Folder", bundle: .module) : Text("Rename Bookmark", bundle: .module)
                }
            ) { bookmark in
                NameInput(confirmTitle: LocalizedStringResource("Save", bundle: .module)) {
                    send(.renameConfirmed(bookmark))
                }
            }
            .confirmationDialog(
                item: $store.destination.move,
                titleVisibility: .visible,
                title: { _ in Text("Move To", bundle: .module) }
            ) { bookmark in
                WithPerceptionTracking {
                    ForEach(store.state.moveTargets(for: bookmark)) { target in
                        Button(target.title) {
                            send(.moveConfirmed(bookmark, toFolderId: target.id))
                        }
                    }
                    Button(LocalizedStringResource("Cancel", bundle: .module), role: .cancel) { }
                }
            } message: { bookmark in
                if store.state.moveTargets(for: bookmark).isEmpty {
                    Text("Create a folder first", bundle: .module)
                }
            }
            .onFirstAppear {
                send(.onFirstAppear)
            }
        }
    }

    private var navigationTitle: Text {
        if let folderName = store.folderName {
            return Text(folderName)
        }
        return Text("Bookmarks", bundle: .module)
    }

    // MARK: - Bookmark Row

    @ViewBuilder
    private func BookmarkRow(_ bookmark: Bookmark) -> some View {
        Button {
            send(.bookmarkTapped(bookmark))
        } label: {
            HStack(spacing: 12) {
                Image(systemSymbol: bookmark.isFolder ? .folder : bookmark.symbol)
                    .font(.title2)
                    .foregroundStyle(tintColor)
                    .frame(width: 32)

                Text(bookmark.name)
                    .font(.body)
                    .foregroundStyle(Color(.Labels.primary))
                    .lineLimit(2)

                Spacer(minLength: 0)

                if bookmark.isFolder {
                    Image(systemSymbol: .chevronRight)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.Labels.quintuple))
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        // Separator goes under the icon too, as in other lists
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .contextMenu {
            if !bookmark.isFolder {
                ContextButton(text: LocalizedStringResource("Copy Link", bundle: .module), symbol: .docOnDoc) {
                    send(.contextMenu(.copyLink, bookmark))
                }
            }

            if !bookmark.isSystem {
                ContextButton(text: LocalizedStringResource("Rename", bundle: .module), symbol: .pencil) {
                    send(.contextMenu(.rename, bookmark))
                }

                ContextButton(text: LocalizedStringResource("Move To Folder", bundle: .module), symbol: .folder) {
                    send(.contextMenu(.move, bookmark))
                }

                ContextButton(text: LocalizedStringResource("Delete", bundle: .module), symbol: .trash, role: .destructive) {
                    send(.contextMenu(.delete, bookmark))
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !bookmark.isSystem {
                Button(role: .destructive) {
                    send(.contextMenu(.delete, bookmark))
                } label: {
                    Label {
                        Text("Delete", bundle: .module)
                    } icon: {
                        Image(systemSymbol: .trash)
                    }
                }
            }
        }
    }

    // MARK: - Name Input

    @ViewBuilder
    private func NameInput(confirmTitle: LocalizedStringResource, _ action: @escaping () -> Void) -> some View {
        WithPerceptionTracking {
            TextField(String(localized: "Name", bundle: .module), text: $store.nameInput)

            Button(LocalizedStringResource("Cancel", bundle: .module), role: .cancel) { }

            // No `.disabled` here: alert doesn't re-evaluate it while typing,
            // empty names are ignored by the reducer instead
            Button(confirmTitle) {
                action()
            }
        }
    }
}

// MARK: - Helpers

private extension Bookmark {
    var symbol: SFSymbol {
        guard let url = absoluteURL?.absoluteString else { return .link }
        if url.contains("showtopic=") { return .textBubble }
        if url.contains("showforum=") || url.contains("act=idx") { return .bubbleLeftAndBubbleRight }
        if url.contains("showuser=") { return .person }
        if url.contains("act=qms") { return .person2 }
        if url.contains("devdb") { return .iphone }
        return .docText
    }
}

// MARK: - Previews

@MainActor
private func bookmarksPreview(
    isAuthorized: Bool = true,
    state: BookmarksFeature.State = BookmarksFeature.State(),
    bookmarks: @escaping @Sendable () async throws -> [Bookmark] = {
        [.mockFolder, .mockForum, .mockTopic, .mockTopicPost, .mockUser, .mockArticle]
    }
) -> some View {
    @Shared(.userSession) var userSession
    $userSession.withLock { $0 = isAuthorized ? UserSession.mock : nil }

    return NavigationStack {
        BookmarksScreen(
            store: Store(initialState: state) {
                BookmarksFeature()
            } withDependencies: {
                $0.apiClient = .previewValue
                $0.apiClient.getBookmarksList = bookmarks
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Authorized") {
    bookmarksPreview()
}

#Preview("Folder") {
    bookmarksPreview(
        state: BookmarksFeature.State(folderId: Bookmark.mockFolder.id, folderName: Bookmark.mockFolder.name),
        bookmarks: { [.mockSubFolder] }
    )
}

#Preview("Unauthorized") {
    bookmarksPreview(isAuthorized: false)
}

#Preview("Empty") {
    bookmarksPreview(bookmarks: { [] })
}

#Preview("Loading") {
    bookmarksPreview(bookmarks: {
        try await Task.sleep(for: .seconds(1000))
        return []
    })
}

#Preview("Error") {
    bookmarksPreview(bookmarks: { throw URLError(.notConnectedToInternet) })
}

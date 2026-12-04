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
                    EmptyState(
                        title: LocalizedStringResource("Log in to see bookmarks", bundle: .module),
                        subtitle: LocalizedStringResource("Bookmarks are synced with your 4PDA account", bundle: .module)
                    )
                } else if store.shouldShowEmptyState {
                    EmptyState(
                        title: LocalizedStringResource("No bookmarks", bundle: .module),
                        subtitle: LocalizedStringResource("Tap “Add To Bookmarks” in topic, forum or article menu, to save it here", bundle: .module)
                    )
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
                    .font(.body)
                    .foregroundStyle(tintColor)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(bookmark.name)
                        .font(.body)
                        .foregroundStyle(Color(.Labels.primary))
                        .lineLimit(2)

                    if !bookmark.isFolder, let url = bookmark.absoluteURL {
                        Text(url.absoluteString)
                            .font(.caption)
                            .foregroundStyle(Color(.Labels.teritary))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                if bookmark.isFolder {
                    Image(systemSymbol: .chevronRight)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.Labels.quintuple))
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    // MARK: - Empty State

    @ViewBuilder
    private func EmptyState(title: LocalizedStringResource, subtitle: LocalizedStringResource) -> some View {
        VStack(spacing: 0) {
            Image(systemSymbol: .bookmark)
                .font(.title)
                .foregroundStyle(tintColor)
                .frame(width: 48, height: 48)
                .padding(.bottom, 8)

            Text(title)
                .font(.title3)
                .bold()
                .foregroundColor(Color(.Labels.primary))
                .padding(.bottom, 6)

            Text(subtitle)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(.Labels.teritary))
                .padding(.horizontal, 55)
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

#Preview {
    NavigationStack {
        BookmarksScreen(
            store: Store(
                initialState: BookmarksFeature.State()
            ) {
                BookmarksFeature()
            } withDependencies: {
                $0.apiClient = .previewValue
            }
        )
    }
}

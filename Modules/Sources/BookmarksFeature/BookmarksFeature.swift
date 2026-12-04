//
//  BookmarksFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 14.09.2024.
//

import Foundation
import ComposableArchitecture
import TCAExtensions
import APIClient
import AnalyticsClient
import PasteboardClient
import ToastClient
import Models
import PersistenceKeys

@Reducer
public struct BookmarksFeature: Reducer, Sendable {

    public init() {}

    // MARK: - Localizations

    public enum Localization {
        static let linkCopied = LocalizedStringResource("Link copied", bundle: .module)
        static let bookmarkDeleted = LocalizedStringResource("Bookmark deleted", bundle: .module)
        static let folderCreated = LocalizedStringResource("Folder created", bundle: .module)
        static let bookmarkRenamed = LocalizedStringResource("Bookmark renamed", bundle: .module)
        static let folderRenamed = LocalizedStringResource("Folder renamed", bundle: .module)
        static let bookmarkMoved = LocalizedStringResource("Bookmark moved", bundle: .module)
    }

    // MARK: - Destinations

    @Reducer
    public enum Destination {
        case createFolder
        @ReducerCaseIgnored
        case rename(Bookmark)
        @ReducerCaseIgnored
        case move(Bookmark)
    }

    /// Folder that bookmark can be moved to, `id == 0` is the root level
    public struct MoveTarget: Equatable, Identifiable, Sendable {
        public let id: Int
        public let title: String
    }

    // MARK: - Context Menu

    public enum ContextMenuAction: Equatable, Sendable {
        case copyLink
        case rename
        case move
        case delete
    }

    // MARK: - State

    @ObservableState
    public struct State: Equatable {
        @Shared(.userSession) var userSession: UserSession?
        @Presents public var destination: Destination.State?

        /// Id of the folder that is being displayed, `0` is the root level
        public let folderId: Int
        public let folderName: String?

        public var bookmarks: [Bookmark] = []
        /// All folders of the account, used to pick where to move a bookmark
        public var allFolders: [Bookmark] = []
        public var nameInput = ""
        public var isLoading = true
        public var isRefreshing = false
        /// Shown instead of the list when bookmarks failed to load and there is nothing to show
        public var hasError = false

        public var isUserAuthorized: Bool {
            return userSession != nil
        }

        public var shouldShowEmptyState: Bool {
            return !isLoading && !hasError && bookmarks.isEmpty
        }

        /// Folders (with full path) the bookmark can be moved to
        public func moveTargets(for bookmark: Bookmark) -> [MoveTarget] {
            let foldersById = Dictionary(allFolders.map { ($0.id, $0) }, uniquingKeysWith: { lhs, _ in lhs })

            func path(of folder: Bookmark) -> [Bookmark]? {
                var result: [Bookmark] = []
                var current: Bookmark? = folder
                var visited = Set<Int>()
                while let node = current {
                    // Folder can't be moved into itself or its own subfolders
                    if node.id == bookmark.id { return nil }
                    guard visited.insert(node.id).inserted else { return nil }
                    result.insert(node, at: 0)
                    current = node.parentId == 0 ? nil : foldersById[node.parentId]
                }
                return result
            }

            var targets: [MoveTarget] = []
            if bookmark.parentId != 0 {
                targets.append(MoveTarget(id: 0, title: String(localized: "Bookmarks", bundle: .module)))
            }
            let folderTargets = allFolders
                .filter { $0.id != bookmark.parentId }
                .compactMap { folder -> MoveTarget? in
                    guard let path = path(of: folder) else { return nil }
                    return MoveTarget(id: folder.id, title: path.map(\.name).joined(separator: " / "))
                }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            return targets + folderTargets
        }

        public init(
            folderId: Int = 0,
            folderName: String? = nil,
            bookmarks: [Bookmark] = [],
            isLoading: Bool = true,
            hasError: Bool = false
        ) {
            self.folderId = folderId
            self.folderName = folderName
            self.bookmarks = bookmarks
            self.isLoading = isLoading
            self.hasError = hasError
        }
    }

    // MARK: - Action

    public enum Action: ViewAction, BindableAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)

        case view(View)
        public enum View {
            case onFirstAppear
            case onRefresh
            case retryButtonTapped
            case bookmarkTapped(Bookmark)
            case contextMenu(ContextMenuAction, Bookmark)
            case createFolderButtonTapped
            case createFolderConfirmed
            case renameConfirmed(Bookmark)
            case moveConfirmed(Bookmark, toFolderId: Int)
        }

        case `internal`(Internal)
        public enum Internal {
            case loadBookmarks
            case userSessionChanged(isAuthorized: Bool)
            case bookmarksResponse(Result<[Bookmark], any Error>)
            case modifyResponse(Bool, success: LocalizedStringResource)
        }

        case delegate(Delegate)
        public enum Delegate {
            case openFolder(id: Int, name: String)
            case openURL(URL)
        }
    }

    // MARK: - Dependencies

    @Dependency(\.apiClient) private var apiClient
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.pasteboardClient) private var pasteboardClient
    @Dependency(\.toastClient) private var toastClient
    @Dependency(\.notificationCenter) private var notificationCenter

    // MARK: - Body

    public var body: some Reducer<State, Action> {
        BindingReducer()

        Reduce<State, Action> { state, action in
            switch action {
            case .binding, .destination:
                return .none

            case .view(.createFolderButtonTapped):
                state.nameInput = ""
                state.destination = .createFolder
                return .none

            case .view(.createFolderConfirmed):
                let name = state.nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                state.nameInput = ""
                guard !name.isEmpty else { return .none }
                return .run { [folderId = state.folderId] send in
                    let status = try await apiClient.addBookmark(folderId, name, .folder)
                    await send(.internal(.modifyResponse(status, success: Localization.folderCreated)))
                } catch: { _, send in
                    await send(.internal(.modifyResponse(false, success: Localization.folderCreated)))
                }

            case let .view(.renameConfirmed(bookmark)):
                let name = state.nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                state.nameInput = ""
                guard !name.isEmpty, name != bookmark.name else { return .none }
                if let index = state.bookmarks.firstIndex(where: { $0.id == bookmark.id }) {
                    state.bookmarks[index] = bookmark.with(parentId: bookmark.parentId, name: name)
                }
                let renamed = bookmark.isFolder ? Localization.folderRenamed : Localization.bookmarkRenamed
                return .run { send in
                    let status = try await apiClient.modifyBookmark(bookmark, bookmark.parentId, name)
                    await send(.internal(.modifyResponse(status, success: renamed)))
                } catch: { _, send in
                    await send(.internal(.modifyResponse(false, success: renamed)))
                }

            case let .view(.moveConfirmed(bookmark, toFolderId)):
                guard toFolderId != bookmark.parentId else { return .none }
                state.bookmarks.removeAll { $0.id == bookmark.id }
                return .run { send in
                    let status = try await apiClient.modifyBookmark(bookmark, toFolderId, bookmark.name)
                    await send(.internal(.modifyResponse(status, success: Localization.bookmarkMoved)))
                } catch: { _, send in
                    await send(.internal(.modifyResponse(false, success: Localization.bookmarkMoved)))
                }

            case let .internal(.modifyResponse(status, success)):
                return .run { send in
                    await toastClient.showToast(status ? ToastMessage(text: success, haptic: .success) : .whoopsSomethingWentWrong)
                    if status {
                        notificationCenter.post(name: .bookmarksUpdated, object: nil)
                    } else {
                        await send(.internal(.loadBookmarks))
                    }
                }

            case .view(.onFirstAppear):
                let sessionPublisher = state.$userSession.publisher
                let observers: Effect<Action> = .merge(
                    // Reload after login and clear after logout
                    .publisher {
                        sessionPublisher
                            .dropFirst()
                            .map { $0 != nil }
                            .removeDuplicates()
                            .map { Action.internal(.userSessionChanged(isAuthorized: $0)) }
                    },
                    .run { send in
                        for await _ in notificationCenter.notifications(named: .bookmarksUpdated) {
                            await send(.internal(.loadBookmarks))
                        }
                    }
                )
                guard state.isUserAuthorized else {
                    state.isLoading = false
                    analyticsClient.reportFullyDisplayed()
                    return observers
                }
                return .merge(.send(.internal(.loadBookmarks)), observers)

            case let .internal(.userSessionChanged(isAuthorized)):
                state.hasError = false
                state.bookmarks = []
                state.allFolders = []
                guard isAuthorized else {
                    state.isLoading = false
                    return .none
                }
                return .send(.internal(.loadBookmarks))

            case .view(.retryButtonTapped):
                state.hasError = false
                return .send(.internal(.loadBookmarks))

            case .view(.onRefresh):
                guard state.isUserAuthorized, !state.isLoading else { return .none }
                state.isRefreshing = true
                return .send(.internal(.loadBookmarks))

            case let .view(.bookmarkTapped(bookmark)):
                switch bookmark.format {
                case .folder:
                    return .send(.delegate(.openFolder(id: bookmark.id, name: bookmark.name)))
                case .url:
                    guard let url = bookmark.absoluteURL else {
                        return .run { _ in await toastClient.showToast(.whoopsSomethingWentWrong) }
                    }
                    return .send(.delegate(.openURL(url)))
                }

            case let .view(.contextMenu(action, bookmark)):
                switch action {
                case .copyLink:
                    guard let url = bookmark.absoluteURL else { return .none }
                    pasteboardClient.copy(url.absoluteString)
                    return .run { _ in
                        await toastClient.showToast(ToastMessage(text: Localization.linkCopied, haptic: .success))
                    }

                case .rename:
                    state.nameInput = bookmark.name
                    state.destination = .rename(bookmark)
                    return .none

                case .move:
                    state.destination = .move(bookmark)
                    return .none

                case .delete:
                    // Optimistically hide the bookmark (and folder contents) right away
                    state.bookmarks.removeAll { $0.id == bookmark.id }
                    return .run { _ in
                        let status = try await apiClient.deleteBookmark(bookmark)
                        let success = ToastMessage(text: Localization.bookmarkDeleted, haptic: .success)
                        await toastClient.showToast(status ? success : .whoopsSomethingWentWrong)
                        notificationCenter.post(name: .bookmarksUpdated, object: nil)
                    } catch: { _, send in
                        await toastClient.showToast(.whoopsSomethingWentWrong)
                        await send(.internal(.loadBookmarks))
                    }
                }

            case .internal(.loadBookmarks):
                guard state.isUserAuthorized else { return .none }
                if !state.isRefreshing && state.bookmarks.isEmpty {
                    state.isLoading = true
                }
                return .run { send in
                    let result = await Result { try await apiClient.getBookmarksList() }
                    await send(.internal(.bookmarksResponse(result)))
                }

            case let .internal(.bookmarksResponse(.success(bookmarks))):
                state.allFolders = bookmarks.filter { !$0.deleted && $0.isFolder }
                state.bookmarks = bookmarks
                    .filter { !$0.deleted && $0.parentId == state.folderId }
                    .sorted { lhs, rhs in
                        // Folders first, then by user-defined order on the site
                        if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
                        return lhs.number < rhs.number
                    }
                state.isLoading = false
                state.isRefreshing = false
                state.hasError = false
                analyticsClient.reportFullyDisplayed()
                return .none

            case let .internal(.bookmarksResponse(.failure(error))):
                state.isLoading = false
                state.isRefreshing = false
                analyticsClient.capture(error)
                analyticsClient.reportFullyDisplayed()
                // Nothing to show - full screen error with retry, otherwise keep stale list and show toast
                guard !state.bookmarks.isEmpty else {
                    state.hasError = true
                    return .none
                }
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }

            case .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
    }
}

extension BookmarksFeature.Destination.State: Equatable {}

// MARK: - Helpers

private extension Bookmark {
    func with(parentId: Int, name: String) -> Bookmark {
        Bookmark(id: id, parentId: parentId, name: name, number: number, format: format, updatedAt: updatedAt, deleted: deleted, isSystem: isSystem)
    }
}

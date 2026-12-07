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

    enum Localization {
        static let linkCopied = LocalizedStringResource("Link copied", bundle: .module)
        static let bookmarkDeleted = LocalizedStringResource("Bookmark deleted", bundle: .module)
        static let bookmarkRenamed = LocalizedStringResource("Bookmark renamed", bundle: .module)
        static let bookmarkMoved = LocalizedStringResource("Bookmark moved", bundle: .module)
        static let folderCreated = LocalizedStringResource("Folder created", bundle: .module)
        static let folderRenamed = LocalizedStringResource("Folder renamed", bundle: .module)
        static let rootFolder = LocalizedStringResource("Bookmarks", bundle: .module)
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

    public struct MoveTarget: Equatable, Identifiable, Sendable {
        public let id: Int
        public let title: String
    }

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

        /// `0` stands for the root level
        public let folderId: Int
        public let folderName: String?

        public var bookmarks: [Bookmark] = []
        public var folders: [Bookmark] = []
        public var nameInput = ""

        public var isLoading = true
        public var isRefreshing = false
        public var hasError = false

        public var isUserAuthorized: Bool {
            return userSession != nil
        }

        public var isEmpty: Bool {
            return !isLoading && !hasError && bookmarks.isEmpty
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

        /// Every folder except the current parent, the bookmark itself and its subfolders
        public func moveTargets(for bookmark: Bookmark) -> [MoveTarget] {
            let foldersById = Dictionary(folders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

            func path(to folder: Bookmark) -> [String]? {
                var names: [String] = []
                var node: Bookmark? = folder
                while let current = node {
                    guard current.id != bookmark.id, names.count <= foldersById.count else { return nil }
                    names.append(current.name)
                    node = foldersById[current.parentId]
                }
                return names.reversed()
            }

            let targets = folders
                .filter { $0.id != bookmark.parentId }
                .compactMap { folder in
                    path(to: folder).map { MoveTarget(id: folder.id, title: $0.joined(separator: " / ")) }
                }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

            guard bookmark.parentId != 0 else { return targets }
            return [MoveTarget(id: 0, title: String(localized: Localization.rootFolder))] + targets
        }

        /// Trimmed name from the input, `nil` if it's blank
        mutating func takeNameInput() -> String? {
            defer { nameInput = "" }
            let name = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : name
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
            case bookmarksResponse(Result<[Bookmark], any Error>)
            case userSessionUpdated(isAuthorized: Bool)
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
            case .view(.onFirstAppear):
                let observers = observeUpdates(of: state)
                guard state.isUserAuthorized else {
                    state.isLoading = false
                    analyticsClient.reportFullyDisplayed()
                    return observers
                }
                return .merge(.send(.internal(.loadBookmarks)), observers)

            case .view(.onRefresh):
                guard state.isUserAuthorized, !state.isLoading else { return .none }
                state.isRefreshing = true
                return .send(.internal(.loadBookmarks))

            case .view(.retryButtonTapped):
                state.hasError = false
                return .send(.internal(.loadBookmarks))

            case let .view(.bookmarkTapped(bookmark)):
                if bookmark.isFolder {
                    return .send(.delegate(.openFolder(id: bookmark.id, name: bookmark.name)))
                }
                guard let url = bookmark.absoluteURL else {
                    return .run { _ in await toastClient.showToast(.whoopsSomethingWentWrong) }
                }
                return .send(.delegate(.openURL(url)))

            case let .view(.contextMenu(.copyLink, bookmark)):
                guard let url = bookmark.absoluteURL else { return .none }
                pasteboardClient.copy(url.absoluteString)
                return .run { _ in
                    await toastClient.showToast(ToastMessage(text: Localization.linkCopied, haptic: .success))
                }

            case let .view(.contextMenu(.rename, bookmark)):
                state.nameInput = bookmark.name
                state.destination = .rename(bookmark)
                return .none

            case let .view(.contextMenu(.move, bookmark)):
                state.destination = .move(bookmark)
                return .none

            case var .view(.contextMenu(.delete, bookmark)):
                state.bookmarks.removeAll { $0.id == bookmark.id }
                bookmark.deleted = true
                return perform(success: Localization.bookmarkDeleted) { [bookmark] in
                    try await apiClient.modifyBookmark(bookmark)
                }

            case .view(.createFolderButtonTapped):
                state.nameInput = ""
                state.destination = .createFolder
                return .none

            case .view(.createFolderConfirmed):
                guard let name = state.takeNameInput() else { return .none }
                return perform(success: Localization.folderCreated) { [folderId = state.folderId] in
                    try await apiClient.addBookmark(folderId, name, .folder)
                }

            case var .view(.renameConfirmed(bookmark)):
                guard let name = state.takeNameInput(), name != bookmark.name else { return .none }
                bookmark.name = name
                let success = bookmark.isFolder ? Localization.folderRenamed : Localization.bookmarkRenamed
                return perform(success: success) { [bookmark] in
                    try await apiClient.modifyBookmark(bookmark)
                }

            case var .view(.moveConfirmed(bookmark, folderId)):
                guard folderId != bookmark.parentId else { return .none }
                state.bookmarks.removeAll { $0.id == bookmark.id }
                bookmark.parentId = folderId
                return perform(success: Localization.bookmarkMoved) { [bookmark] in
                    try await apiClient.modifyBookmark(bookmark)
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

            case let .internal(.bookmarksResponse(.success(response))):
                let bookmarks = response.filter { !$0.deleted }
                state.folders = bookmarks.filter(\.isFolder)
                state.bookmarks = bookmarks
                    .filter { $0.parentId == state.folderId }
                    .sorted(by: Bookmark.displayOrder)
                state.isLoading = false
                state.isRefreshing = false
                state.hasError = false
                analyticsClient.reportFullyDisplayed()
                return .none

            case let .internal(.bookmarksResponse(.failure(error))):
                state.isLoading = false
                state.isRefreshing = false
                state.hasError = state.bookmarks.isEmpty
                analyticsClient.capture(error)
                analyticsClient.reportFullyDisplayed()
                guard !state.hasError else { return .none }
                return .run { _ in await toastClient.showToast(.whoopsSomethingWentWrong) }

            case let .internal(.userSessionUpdated(isAuthorized)):
                state.bookmarks = []
                state.folders = []
                state.hasError = false
                state.isLoading = isAuthorized
                return isAuthorized ? .send(.internal(.loadBookmarks)) : .none

            case .binding, .destination, .delegate:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
    }

    // MARK: - Effects

    private func observeUpdates(of state: State) -> Effect<Action> {
        let userSession = state.$userSession.publisher
        return .merge(
            .publisher {
                userSession
                    .dropFirst()
                    .map { $0 != nil }
                    .removeDuplicates()
                    .map { Action.internal(.userSessionUpdated(isAuthorized: $0)) }
            },
            .run { send in
                for await _ in notificationCenter.notifications(named: .bookmarksUpdated) {
                    await send(.internal(.loadBookmarks))
                }
            }
        )
    }

    /// Runs bookmark modification, on success notifies all bookmark screens, otherwise reloads current one
    private func perform(
        success: LocalizedStringResource,
        _ operation: @escaping @Sendable () async throws -> Bool
    ) -> Effect<Action> {
        return .run { send in
            do {
                guard try await operation() else { throw BookmarkError.rejected }
                await toastClient.showToast(ToastMessage(text: success, haptic: .success))
                notificationCenter.post(name: .bookmarksUpdated, object: nil)
            } catch {
                analyticsClient.capture(error)
                await toastClient.showToast(.whoopsSomethingWentWrong)
                await send(.internal(.loadBookmarks))
            }
        }
    }
}

extension BookmarksFeature.Destination.State: Equatable {}

// MARK: - Helpers

private enum BookmarkError: Error {
    case rejected
}

private extension Bookmark {
    /// Folders first, then in order set by user on the site
    static func displayOrder(_ lhs: Bookmark, _ rhs: Bookmark) -> Bool {
        if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
        return lhs.number < rhs.number
    }
}

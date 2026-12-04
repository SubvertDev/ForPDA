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
    }

    // MARK: - Context Menu

    public enum ContextMenuAction: Equatable, Sendable {
        case copyLink
        case delete
    }

    // MARK: - State

    @ObservableState
    public struct State: Equatable {
        @Shared(.userSession) var userSession: UserSession?

        /// Id of the folder that is being displayed, `0` is the root level
        public let folderId: Int
        public let folderName: String?

        public var bookmarks: [Bookmark] = []
        public var isLoading = true
        public var isRefreshing = false

        public var isUserAuthorized: Bool {
            return userSession != nil
        }

        public var shouldShowEmptyState: Bool {
            return !isLoading && bookmarks.isEmpty
        }

        public init(
            folderId: Int = 0,
            folderName: String? = nil,
            bookmarks: [Bookmark] = []
        ) {
            self.folderId = folderId
            self.folderName = folderName
            self.bookmarks = bookmarks
        }
    }

    // MARK: - Action

    public enum Action: ViewAction {
        case view(View)
        public enum View {
            case onFirstAppear
            case onRefresh
            case bookmarkTapped(Bookmark)
            case contextMenu(ContextMenuAction, Bookmark)
        }

        case `internal`(Internal)
        public enum Internal {
            case loadBookmarks
            case bookmarksResponse(Result<[Bookmark], any Error>)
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
        Reduce<State, Action> { state, action in
            switch action {
            case .view(.onFirstAppear):
                guard state.isUserAuthorized else {
                    state.isLoading = false
                    analyticsClient.reportFullyDisplayed()
                    return .none
                }
                return .merge(
                    .send(.internal(.loadBookmarks)),
                    .run { send in
                        for await _ in notificationCenter.notifications(named: .bookmarksUpdated) {
                            await send(.internal(.loadBookmarks))
                        }
                    }
                )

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
                if !state.isRefreshing && state.bookmarks.isEmpty {
                    state.isLoading = true
                }
                return .run { send in
                    let result = await Result { try await apiClient.getBookmarksList() }
                    await send(.internal(.bookmarksResponse(result)))
                }

            case let .internal(.bookmarksResponse(.success(bookmarks))):
                state.bookmarks = bookmarks
                    .filter { !$0.deleted && $0.parentId == state.folderId }
                    .sorted { lhs, rhs in
                        // Folders first, then by user-defined order on the site
                        if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
                        return lhs.number < rhs.number
                    }
                state.isLoading = false
                state.isRefreshing = false
                analyticsClient.reportFullyDisplayed()
                return .none

            case let .internal(.bookmarksResponse(.failure(error))):
                state.isLoading = false
                state.isRefreshing = false
                analyticsClient.capture(error)
                analyticsClient.reportFullyDisplayed()
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }

            case .delegate:
                return .none
            }
        }
    }
}

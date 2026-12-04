//
//  ArticleFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 21.03.2024.
//

import Foundation
import ComposableArchitecture
import TCAExtensions
import Models
import APIClient
import CacheClient
import PasteboardClient
import HapticClient
import AnalyticsClient
import ToastClient
import NotificationsClient
import AuthFeature
import ParsingClient

@Reducer
public struct ArticleFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Enums
    
    public enum ArticleMenuAction: Sendable {
        case copyLink
        case shareLink
        case addToBookmarks
    }
    
    // MARK: - Localizations
    
    public enum Localization {
        static let linkCopied = LocalizedStringResource("Link Copied", bundle: .module)
    }
    
    // MARK: - Destinations
    
    @Reducer
    public enum Destination {
        @ReducerCaseIgnored
        case share(URL)
        
        case auth(AuthFeature)
        
        // Alert
        @ReducerCaseIgnored
        case alert(AlertState<Alert>)
        public enum Alert { case ok }
        
        @CasePathable
        public enum Action {
            case alert(Alert)
            case auth(AuthFeature.Action)
        }
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        public enum Field: Sendable { case comment }

        @Shared(.userSession) public var userSession: UserSession?
        @Presents public var destination: Destination.State?
        public var articlePreview: ArticlePreview
        public var article: Article?
        public var elements: [ArticleElement]?
        public var isLoading: Bool
        public var isRefreshing: Bool
        public var comments: IdentifiedArrayOf<CommentFeature.State>
        public var replyComment: Comment?
        public var commentText: String
        public var isUploadingComment: Bool
        public var isUploadingPollVote: Bool
        public var isShowingVoteResults: Bool
        public var focus: Field?
        
        var pendingScrollToId: Int?
        var scrollToId: Int?
        
        public var canComment: Bool {
            return article?.canComment ?? false
        }
        public var isArticleExpired: Bool {
            return article?.isExpired ?? false
        }
        public var isAuthorized: Bool {
            return userSession != nil
        }
        
        var refreshRequestFinished = false
        var refreshTimePassed = false
        
        
        public init(
            destination: Destination.State? = nil,
            articlePreview: ArticlePreview,
            article: Article? = nil,
            isLoading: Bool = false,
            isRefreshing: Bool = false,
            comments: IdentifiedArrayOf<CommentFeature.State> = [],
            scrollToId: Int? = nil,
            replyComment: Comment? = nil,
            commentText: String = "",
            isUploadingComment: Bool = false,
            isUploadingPollVote: Bool = false,
            isShowingVoteResults: Bool = false,
            focus: Field? = nil
        ) {
            self.destination = destination
            self.articlePreview = articlePreview
            self.article = article
            self.isLoading = isLoading
            self.isRefreshing = isRefreshing
            self.comments = comments
            self.pendingScrollToId = scrollToId
            self.replyComment = replyComment
            self.commentText = commentText
            self.isUploadingComment = isUploadingComment
            self.isUploadingPollVote = isUploadingPollVote
            self.isShowingVoteResults = isShowingVoteResults
            self.focus = focus
        }
    }
    
    // MARK: - Action
    
    public enum Action: BindableAction {
        case destination(PresentationAction<Destination.Action>)
        case binding(BindingAction<State>)
        case backButtonTapped
        case bookmarkButtonTapped
        case notImplementedButtonTapped
        case menuActionTapped(ArticleMenuAction)
        case linkShared(Bool, URL)
        case linkInTextTapped(URL)
        case onAppear
        case onRefresh
        case pollVoteButtonTapped(Int, [Int])
        case comments(IdentifiedActionOf<CommentFeature>)
        case sendCommentButtonTapped
        case removeReplyCommentButtonTapped
        
        case _checkLoading
        case _stopRefreshingIfFinished
        case _articleResponse(Result<Article, any Error>)
        case _commentResponse(Result<CommentResponseType, any Error>)
        case _parseArticleElements(Result<[ArticleElement], any Error>)
        case _pollVoteResponse(Result<Bool, any Error>)
        
        case delegate(Delegate)
        public enum Delegate {
            case handleDeeplink(Int)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.apiClient) var apiClient
    @Dependency(\.cacheClient) var cacheClient
    @Dependency(\.toastClient) var toastClient
    @Dependency(\.hapticClient) var hapticClient
    @Dependency(\.parsingClient) var parsingClient
    @Dependency(\.analyticsClient) var analyticsClient
    @Dependency(\.pasteboardClient) var pasteboardClient
    @Dependency(\.notificationsClient) var notificationsClient
    @Dependency(\.notificationCenter) var notificationCenter
    @Dependency(\.openURL) var openURL
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.continuousClock) var clock
    
    // MARK: - Cancellable
    
    enum CancelID {
        case loading
    }
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce<State, Action> { state, action in
            switch action {
            case let .comments(.element(id, action)):
                guard state.isAuthorized else { return .none }
                if case .replyButtonTapped = action {
                    if let comment = state.comments[id: id]?.comment {
                        state.commentText = "\(comment.authorName),\n"
                        state.replyComment = comment
                        state.focus = .comment
                    }
                }
                return .none
                
            case .destination(.presented(.auth(.delegate(.loginSuccess(userId: _))))):
                state.destination = nil
                return .none
                
            case .comments:
                return .none
                
            case .binding, .delegate, .destination:
                return .none
                
            case let .linkInTextTapped(url):
                return .run { send in
                    if let components = URLComponents(url: url, resolvingAgainstBaseURL: true) {
                        if let host = components.host,
                           host.contains("4pda") {
                            // TODO: Already has one in AppFeature, make DeeplinkHandler?
                            let regex = #//([\d]{6})//#
                            let match = url.absoluteString.firstMatch(of: regex)
                            if let match, let id = Int(match.output.1) {
                                await send(.delegate(.handleDeeplink(id)))
                                return
                            }
                            // TODO: Redirect case fallthrough
                        }
                    }
                    await openURL(url)
                }
                
            case let .menuActionTapped(action):
                return handleMenuOptions(action: action, state: &state)
                
            case .linkShared:
                state.destination = nil
                return .none
                
            case .onAppear:
                guard state.article == nil else {
                    analyticsClient.reportFullyDisplayed()
                    return .none
                }
                return .merge([
                    loadingIndicator(),
                    getArticle(id: state.articlePreview.id),
                    .run { [pendingScrollToId = state.pendingScrollToId] _ in
                        // `siteMention` notifications encode mentioned comment id in the trailing identifier segment
                        // When opening an article from such deeplink, clear matching delivered notifications
                        guard let pendingScrollToId else { return }
                        await notificationsClient.removeNotifications(timestamps: [TimeInterval(pendingScrollToId)])
                    },
                    .publisher {
                        state.$userSession.publisher.dropFirst()
                            .map { _ in Action.onRefresh }
                    },
                    .publisher { [id = state.articlePreview.id] in
                        notificationsClient.eventPublisher()
                            .dropFirst() // Notification with last comment always comes with article
                            .filter { $0 == .site(id) }
                            .map { _ in Action.onRefresh }
                    }
                ])
                
            case .onRefresh:
                guard !state.isLoading else { return .none }
                state.isRefreshing = true
                return .merge([
                    .run { send in
                        await hapticClient.play(.light)
                        try await Task.sleep(for: .seconds(1.5))
                        await send(._stopRefreshingIfFinished)
                    },
                    getArticle(id: state.articlePreview.id, useCache: false)
                ])
                
            case ._stopRefreshingIfFinished:
                if state.refreshRequestFinished {
                    state.isRefreshing = false
                    state.refreshTimePassed = false
                    state.refreshRequestFinished = false
                } else {
                    state.refreshTimePassed = true
                }
                return .none
                
            case let .pollVoteButtonTapped(pollId, selections):
                state.isUploadingPollVote = true
                return .run { send in
                    let result = await Result { try await apiClient.voteInPoll(pollId, selections) }
                    await send(._pollVoteResponse(result))
                }
                
            case .backButtonTapped:
                return .run { _ in await dismiss() }
                
            case .bookmarkButtonTapped:
                state.destination = .alert(.notImplemented)
                return .run { _ in
                    await hapticClient.play(.rigid)
                }
                
            case .notImplementedButtonTapped:
                state.destination = .alert(.notImplemented)
                return .none
                
            case .sendCommentButtonTapped:
                guard state.isAuthorized else {
                    state.destination = .auth(AuthFeature.State())
                    return .none
                }
                
                state.isUploadingComment = true
                
                return .run { [articleId = state.articlePreview.id,
                               replyComment = state.replyComment,
                               message = state.commentText] send in
                    let parentId = replyComment?.id ?? 0
                    let result = await Result { try await apiClient.replyToComment(articleId, parentId, message) }
                    await send(._commentResponse(result))
                }
                
            case .removeReplyCommentButtonTapped:
                if let replyComment = state.replyComment,
                   state.commentText == "\(replyComment.authorName),\n" {
                    state.commentText = ""
                    state.focus = nil
                }
                state.replyComment = nil
                return .none
                
            case ._checkLoading:
                if state.article == nil {
                    state.isLoading = true
                }
                return .none
                
            case ._articleResponse(.success(let article)):
                if state.refreshTimePassed {
                    state.isRefreshing = false
                    state.refreshTimePassed = false
                    state.refreshRequestFinished = false
                } else {
                    state.refreshRequestFinished = true
                }
                
                // Outer && inner deeplink case
                if state.articlePreview.date.timeIntervalSince1970 == 0 || state.articlePreview.title.isEmpty {
                    state.articlePreview = ArticlePreview.makeFromArticle(article)
                }
                
                state.article = article
                
                if let poll = article.poll {
                    state.isShowingVoteResults = poll.isVoted
                }
                
                for (index, comment) in article.comments.enumerated() {
                    let commentFeature = CommentFeature.State(
                        comment: comment,
                        articleId: state.articlePreview.id,
                        isArticleExpired: state.isArticleExpired,
                        canComment: state.canComment
                    )
                    
                    if let feature = state.comments[id: comment.id] {
                        // If comment is not new and changed, update it
                        if feature.comment != comment {
                            state.comments[id: comment.id] = commentFeature
                        } // If comment did change, do nothing
                    } else {
                        // If comment is new
                        state.comments.insert(commentFeature, at: index)
                    }
                }
                
                // TODO: Cache articles parsing result
                return .merge(
                    .run { send in
                        let result = await Result { try await parsingClient.parseArticleElements(article) }
                        await send(._parseArticleElements(result))
                    },
                    .cancel(id: CancelID.loading)
                )
                
            case ._articleResponse(.failure):
                state.isLoading = false
                state.destination = .alert(.error)
                analyticsClient.reportFullyDisplayed()
                return .cancel(id: CancelID.loading)
                
            case let ._commentResponse(.success(type)):
                state.isUploadingComment = false
                state.focus = nil
                guard !type.isError else { return showToast(type: type) }
                state.commentText.removeAll()
                state.replyComment = nil
                return .merge(
                    getArticle(id: state.articlePreview.id, useCache: false),
                    showToast(type: type)
                )
                
            case let ._commentResponse(.failure(error)):
                print(error) // TODO: Catch to Issue
                state.isUploadingComment = false
                state.destination = .alert(.error)
                return .none
                
            case ._parseArticleElements(.success(let elements)):
                state.elements = elements
                state.isLoading = false
                if let pendingScrollToId = state.pendingScrollToId {
                    state.scrollToId = pendingScrollToId
                    state.pendingScrollToId = nil
                }
                analyticsClient.reportFullyDisplayed()
                return .run { _ in
                    var urls: [URL] = []
                    for case let .image(image) in elements {
                        urls.append(image.url)
                    }
                    await cacheClient.preloadImages(urls)
                }
                
            case ._parseArticleElements(.failure):
                state.isLoading = false
                state.destination = .alert(.error)
                analyticsClient.reportFullyDisplayed()
                return .none
                
            case ._pollVoteResponse(.success):
                state.isUploadingPollVote = false
                state.isShowingVoteResults = true
                return .run { _ in
                    await hapticClient.play(.success)
                }
                
            case ._pollVoteResponse(.failure):
                state.isUploadingPollVote = false
                state.destination = .alert(.error)
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        .forEach(\.comments, action: \.comments) {
            CommentFeature()
        }

        Analytics()
    }
    
    // MARK: - Shared Logic
        
    private func loadingIndicator() -> EffectOf<Self> {
        return .run { send in
            try await clock.sleep(for: .seconds(0.5))
            await send(._checkLoading)
        }
        .cancellable(id: CancelID.loading)
    }
    
    private func getArticle(id: Int, useCache: Bool = true) -> EffectOf<Self> {
        return .run { send in
            do {
                for try await article in try await apiClient.getArticle(id: id, policy: useCache ? .cacheAndLoad : .skipCache) {
                    await send(._articleResponse(.success(article)))
                }
            } catch {
                await send(._articleResponse(.failure(error)))
            }
        }
    }
    
    private func handleMenuOptions(action: ArticleMenuAction, state: inout State) -> Effect<Action> {
        switch action {
        case .copyLink:
            pasteboardClient.copy(state.articlePreview.url.absoluteString)
            return .run { _ in
                let toast = ToastMessage(text: Localization.linkCopied, haptic: .success)
                await toastClient.showToast(toast)
            }
            
        case .shareLink:
            state.destination = .share(state.articlePreview.url)
            
        case .addToBookmarks:
            let title = state.article?.title ?? state.articlePreview.title
            return .run { [url = state.articlePreview.url, title] _ in
                let status = try await apiClient.addBookmark(0, title, .url(url: url))
                await toastClient.showToast(status ? .addedToBookmarks : .whoopsSomethingWentWrong)
                if status { notificationCenter.post(name: .bookmarksUpdated, object: nil) }
            } catch: { error, _ in
                analyticsClient.capture(error)
                await toastClient.showToast(.whoopsSomethingWentWrong)
            }
        }
        
        return .none
    }
    
    private func showToast(type: CommentResponseType) -> Effect<Action> {
        return .run { _ in
            let toast = ToastMessage(
                text: type.description,
                isError: type.isError,
                haptic: type.isError ? .error : .success
            )
            await toastClient.showToast(toast)
        }
    }
}

extension ArticleFeature.Destination.State: Equatable {}

// MARK: - Alert Extension

extension AlertState where Action == ArticleFeature.Destination.Alert {
    nonisolated(unsafe) static let error = Self {
        TextState("Whoops!", bundle: .module)
    } actions: {
        ButtonState(role: .cancel, action: .ok) {
            TextState("OK")
        }
    } message: {
        TextState("Something went wrong while loading this article :(", bundle: .module)
    }
}

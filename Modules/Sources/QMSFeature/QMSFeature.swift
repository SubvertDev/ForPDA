//
//  QMSFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 17.11.2024.
//

import Foundation
import ComposableArchitecture
import APIClient
import QMSClient
import PersistenceKeys
import Models
import AnalyticsClient
import NotificationsClient
import TCAExtensions
import ExyteChat

@Reducer
public struct QMSFeature: Reducer, Sendable {
    
    public init() {}
    
    private enum CancelID: Hashable {
        case observe
        case triggers
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents var alert: AlertState<Action.Alert>?
        
        @Shared(.appSettings) var appSettings: AppSettings
        @Shared(.userSession) var userSession: UserSession?
        
        public let chatId: Int
        public var chat: QMSChat?
        public var messages: [Message] = []
        
        var hasMoreOlderMessages = true
        var isLoadingMore = false
        var isSending = false
        
        var draftText = ""
        var draftSnapshot = ""
        
        public var title: String {
            if let chat {
                return chat.partnerName + " - " + chat.name
            } else {
                return ""
            }
        }
        
        public init(chatId: Int) {
            self.chatId = chatId
        }
    }
    
    // MARK: - Action
    
    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        
        case alert(PresentationAction<Alert>)
        public enum Alert {
            case ok
        }
        
        case view(View)
        public enum View {
            case onAppear
            case sendMessageButtonTapped(DraftMessage)
            case loadMoreTriggered
            case urlTapped(URL)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case sync
            case syncFinished(Result<Void, any Error>)
            case olderLoaded(Result<Void, any Error>)
            case snapshotUpdated(QMSDialogSnapshot)
            case messageSendError(any Error)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case handleUrl(URL)
            case fullyRead(_ userId: Int)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.qmsClient) private var qmsClient
    @Dependency(\.qmsStore) private var qmsStore
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.notificationCenter) private var notificationCenter
    @Dependency(\.notificationsClient) private var notificationsClient
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce<State, Action> { state, action in
            switch action {
            case .alert, .delegate:
                return .none
                
            case .view(.onAppear):
                // onAppear fires again when returning from pushed screens, so long-running effects are restarted, not duplicated
                return .merge([
                    .run { [id = state.chatId] send in
                        for await snapshot in await qmsStore.observe(dialogId: id) {
                            await send(.internal(.snapshotUpdated(snapshot)))
                        }
                    }
                    .cancellable(id: CancelID.observe, cancelInFlight: true),
                    
                    .send(.internal(.sync)),
                    
                    .merge(
                        .run { send in
                            for await _ in notificationCenter.notifications(named: .sceneBecomeActive) {
                                await send(.internal(.sync))
                            }
                        },
                        .run { [chatId = state.chatId] send in
                            for await notification in notificationsClient.eventPublisher().values {
                                if case let .qms(id) = notification, chatId == id {
                                    await send(.internal(.sync))
                                }
                            }
                        }
                    )
                    .cancellable(id: CancelID.triggers, cancelInFlight: true)
                ])
                
            case let .view(.sendMessageButtonTapped(draftMessage)):
                guard !state.isSending, !draftMessage.text.isEmpty else { return .none }
                
                state.draftText = ""
                state.draftSnapshot = draftMessage.text
                state.isSending = true
                
                return .run { [chatId = state.chatId, message = draftMessage.text] send in
                    try await qmsClient.sendMessage(chatId: chatId, message: message)
                    // Don't rely on socket event, it may never come for the current chat
                    await send(.internal(.sync))
                } catch: { error, send in
                    await send(.internal(.messageSendError(error)))
                }
                
            case .view(.loadMoreTriggered):
                guard !state.isLoadingMore, state.hasMoreOlderMessages else { return .none }
                state.isLoadingMore = true
                return .run { [id = state.chatId] send in
                    let result = await Result { try await qmsStore.loadOlder(dialogId: id) }
                    await send(.internal(.olderLoaded(result)))
                }
                
            case let .internal(.messageSendError(error)):
                state.isSending = false
                state.draftText = state.draftSnapshot
                state.alert = .somethingWentWrong
                analyticsClient.capture(error)
                return .none
                
            case let .view(.urlTapped(url)):
                guard url.absoluteString.contains("act=findpost"),
                      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let act = components.queryItems?.first(where: { $0.name == "act" })?.value,
                      act == "findpost",
                      let pidRaw = components.queryItems?.first(where: { $0.name == "pid"})?.value,
                      let pid = Int(pidRaw)
                else {
                    return .send(.delegate(.handleUrl(url)))
                }
                
                return .run { [topicShowAllPosts = state.appSettings.topicShowAllPostsFilter] send in
                    @Dependency(\.apiClient) var api
                    let request = JumpForumRequest(
                        postId: pid,
                        topicId: 0,
                        postsFilter: topicShowAllPosts ? .all : .exceptDeleted,
                        type: .post
                    )
                    let response = try await api.jumpForum(request: request)
                    let url = URL(string: "https://4pda.to/forum/index.php?showtopic=\(response.id)&view=findpost&p=\(response.postId)")!
                    await send(.delegate(.handleUrl(url)))
                }
                
            case .internal(.sync):
                return .run { [id = state.chatId] send in
                    let result = await Result { try await qmsStore.sync(dialogId: id) }
                    await send(.internal(.syncFinished(result)))
                    
                    // Chat is not marked as read if it failed to load
                    guard case .success = result, let snapshot = await qmsStore.snapshot(dialogId: id) else { return }
                    await notificationsClient.removeNotifications(ids: [id])
                    await send(.delegate(.fullyRead(snapshot.chat.partnerId)))
                }
                
            case let .internal(.syncFinished(result)):
                state.draftSnapshot = ""
                state.isSending = false
                
                if case let .failure(error) = result {
                    analyticsClient.capture(error)
                    // Failed background refresh of a shown chat is not worth an alert
                    if state.chat == nil {
                        state.alert = .somethingWentWrong
                    }
                }
                analyticsClient.reportFullyDisplayed()
                return .none
                
            case let .internal(.olderLoaded(result)):
                state.isLoadingMore = false
                if case let .failure(error) = result {
                    analyticsClient.capture(error)
                }
                return .none
                
            case let .internal(.snapshotUpdated(snapshot)):
                state.chat = snapshot.chat
                state.hasMoreOlderMessages = snapshot.hasMoreOlder
                state.messages = makeLocalMessages(
                    from: snapshot.chat.messages,
                    chat: snapshot.chat,
                    currentUserId: state.userSession?.userId ?? 0
                )
                return .none
                
            case .binding:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        
        // Disabled until redesign
        // Analytics()
    }
    
    // MARK: - Shared Logic
    
    private func makeLocalMessages(
        from remoteMessages: [QMSMessage],
        chat: QMSChat,
        currentUserId: Int
    ) -> [Message] {
        var localMessages = remoteMessages.map { remoteMessage in
            let isCurrentUser = currentUserId == remoteMessage.senderId
            let user = User(
                id: String(remoteMessage.senderId),
                name: isCurrentUser ? "You" : chat.partnerName,
                avatarURL: isCurrentUser ? nil : chat.avatarUrl ?? Links.defaultQMSAvatar,
                isCurrentUser: isCurrentUser
            )
            
            return Message(
                id: String(remoteMessage.id),
                user: user,
                status: .none,
                createdAt: remoteMessage.date,
                text: remoteMessage.processedText
            )
        }
        
        for index in localMessages.indices {
            guard localMessages[index].user.isCurrentUser else { continue }
            localMessages[index].status = .read
        }
        
        for index in localMessages.indices.suffix(chat.unreadCount) {
            guard localMessages[index].user.isCurrentUser else { continue }
            localMessages[index].status = .sent
        }
        
        return localMessages
    }
    }

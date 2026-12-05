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
import UploadBoxFeature

@Reducer
public struct QMSFeature: Reducer, Sendable {
    
    public init() {}
    
    private enum CancelID: Hashable {
        case observe
        case triggers
        case render
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents var alert: AlertState<Action.Alert>?
        
        @Shared(.appSettings) var appSettings: AppSettings
        @Shared(.userSession) var userSession: UserSession?
        
        public let chatId: Int
        public var chat: QMSChat?
        /// Feed rows, built in background from `chat`
        public var items: [QMSChatItem] = []
        /// Incremented to scroll the feed to the newest message
        var scrollToBottomRequest = 0
        
        /// Messages sent from this device and not confirmed by the server yet
        public var outgoing: [QMSOutgoingMessage] = []
        
        var hasMoreOlderMessages = true
        var isLoadingMore = false
        
        var draftText = ""
        var upload = UploadBoxFeature.State.qms
        var isAttachmentsShown = false
        
        var uploadedAttachments: [QMSOutgoingMessage.Attachment] {
            upload.files.compactMap { file in
                guard let id = file.serverId, file.uploadingError == nil else { return nil }
                return QMSOutgoingMessage.Attachment(id: id, name: file.name)
            }
        }
        
        var canSend: Bool {
            let hasText = !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return !upload.isAnyFileUploading && (hasText || !uploadedAttachments.isEmpty)
        }
        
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
            case sendMessageButtonTapped
            case attachButtonTapped
            case retryMessageTapped(UUID)
            case discardMessageTapped(UUID)
            case loadMoreTriggered
            case urlTapped(URL)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case sync
            case syncFinished(Result<Void, any Error>)
            case olderLoaded(Result<Void, any Error>)
            case snapshotUpdated(QMSDialogSnapshot)
            case itemsBuilt([QMSChatItem])
        }
        
        case upload(UploadBoxFeature.Action)
        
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
        
        Scope(state: \.upload, action: \.upload) {
            UploadBoxFeature()
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case .alert, .delegate, .upload:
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
                
            case .view(.sendMessageButtonTapped):
                guard state.canSend else { return .none }
                let text = state.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
                let attachments = state.uploadedAttachments
                
                // Message shows up in the feed right away, failures stay there with retry
                state.draftText = ""
                state.upload = .qms
                state.isAttachmentsShown = false
                state.scrollToBottomRequest += 1
                
                return .run { [chatId = state.chatId] _ in
                    await qmsStore.send(dialogId: chatId, text: text, attachments: attachments)
                }
                
            case .view(.attachButtonTapped):
                state.isAttachmentsShown.toggle()
                return .none
                
            case let .view(.retryMessageTapped(id)):
                return .run { [chatId = state.chatId] _ in
                    await qmsStore.retry(dialogId: chatId, messageId: id)
                }
                
            case let .view(.discardMessageTapped(id)):
                return .run { [chatId = state.chatId] _ in
                    await qmsStore.discard(dialogId: chatId, messageId: id)
                }
                
            case .view(.loadMoreTriggered):
                guard !state.isLoadingMore, state.hasMoreOlderMessages else { return .none }
                state.isLoadingMore = true
                return .merge(
                    buildItems(state),
                    .run { [id = state.chatId] send in
                        let result = await Result { try await qmsStore.loadOlder(dialogId: id) }
                        await send(.internal(.olderLoaded(result)))
                    }
                )
                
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
                return buildItems(state)
                
            case let .internal(.snapshotUpdated(snapshot)):
                state.chat = snapshot.chat
                state.hasMoreOlderMessages = snapshot.hasMoreOlder
                state.outgoing = snapshot.outgoing
                return buildItems(state)
                
            case let .internal(.itemsBuilt(items)):
                state.items = items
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
    
    /// Builds feed rows off the main thread, BB rendering of new messages may take a while
    private func buildItems(_ state: State) -> Effect<Action> {
        guard let chat = state.chat else { return .none }
        return .run { [
            userId = state.userSession?.userId ?? 0,
            isLoadingOlder = state.isLoadingMore,
            outgoing = state.outgoing
        ] send in
            let items = QMSChatItemsBuilder.build(
                messages: chat.messages,
                outgoing: outgoing,
                chat: chat,
                currentUserId: userId,
                isLoadingOlder: isLoadingOlder,
                render: QMSMessageRenderer.shared.render(_:)
            )
            await send(.internal(.itemsBuilt(items)))
        }
        .cancellable(id: CancelID.render, cancelInFlight: true)
    }
}

private extension UploadBoxFeature.State {
    static var qms: Self {
        var state = UploadBoxFeature.State(type: .bbPanel)
        state.isQms = true
        return state
    }
}

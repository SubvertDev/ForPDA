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
import UploadBoxFeature
import BBPanelFeature

@Reducer
public struct QMSFeature: Reducer, Sendable {
    
    public init() {}
    
    let defaultOffset = -30
    
    // MARK: - Enums
    
    public enum LoadKind {
        case latest // initial/refresh
        case older  // pagination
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
        
        var showUploadBox = false
        var upload = UploadBoxFeature.State(type: .qms, isQms: true)
        
        var showBBPanel = false
        var bbPanel = BBPanelFeature.State(for: .qms)
        var textRange: NSRange? = nil
        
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
            case paperclipButtonTapped
            case bbButtonTapped
            case sendMessageButtonTapped(DraftMessage)
            case loadMoreTriggered
            case urlTapped(URL)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case loadChat
            case chatLoaded(Result<QMSChat, any Error>, LoadKind)
            case messageSendSucceeded
            case messageSendError(any Error)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case handleUrl(URL)
            case fullyRead(_ userId: Int)
        }
        
        case upload(UploadBoxFeature.Action)
        case bbPanel(BBPanelFeature.Action)
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.qmsClient) private var qmsClient
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.notificationCenter) private var notificationCenter
    @Dependency(\.notificationsClient) private var notificationsClient
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Scope(\.upload, action: \.upload) {
            UploadBoxFeature()
        }
        
        Scope(\.bbPanel, action: \.bbPanel) {
            BBPanelFeature()
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case let .upload(.delegate(.fileHasBeenTapped(serverId, name))):
                guard let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                      let url = URL(string: "https://4pda.to/forum/dl/post/\(serverId)/\(encodedName)")
                else { return .none }
                
                return .send(.delegate(.handleUrl(url)))
                
            case let .bbPanel(.delegate(.tagTapped(tag))):
                if let nsRange = state.textRange,
                   let range = Range(nsRange, in: state.draftText),
                   !state.draftText.isEmpty {
                    // If we're inserting bb code without selected range
                    if range.isEmpty {
                        let location = nsRange.location + tag.0.utf16.count
                        state.draftText.insert(contentsOf: "\(tag.0)\(tag.1)", at: range.lowerBound)
                        state.textRange = NSRange(location: location, length: 0)
                    } else {
                        state.draftText.insert(contentsOf: tag.1, at: range.upperBound)
                        state.draftText.insert(contentsOf: tag.0, at: range.lowerBound)
                        state.textRange = NSRange(
                            location: nsRange.location + tag.0.utf16.count,
                            length: nsRange.length
                        )
                    }
                } else {
                    state.draftText = "\(tag.0)\(tag.1)"
                    state.textRange = NSRange(location: tag.0.utf16.count, length: 0)
                }
                return .none
                
            case .alert, .delegate, .upload, .bbPanel:
                return .none
                
            case .view(.paperclipButtonTapped):
                // Don't hide the box while files are uploading
                guard !(state.showUploadBox && state.upload.isAnyFileUploading) else { return .none }
                
                state.showUploadBox.toggle()
                if state.showUploadBox {
                    state.showBBPanel = false
                }
                return .none
                
            case .view(.bbButtonTapped):
                // Don't switch panels while files are uploading
                guard !(state.showUploadBox && state.upload.isAnyFileUploading) else { return .none }
                
                state.showBBPanel.toggle()
                if state.showBBPanel {
                    state.showUploadBox = false
                }
                return .none
                
            case .view(.onAppear):
                return .merge([
                    .send(.internal(.loadChat)),
                    .run { send in
                        for await _ in notificationCenter.notifications(named: .sceneBecomeActive) {
                            await send(.internal(.loadChat))
                        }
                    },
                    .run { [chatId = state.chatId] send in
                        for await notification in notificationsClient.eventPublisher().values {
                            if case let .qms(id) = notification, chatId == id {
                                await send(.internal(.loadChat))
                            }
                        }
                    }
                ])
                
            case let .view(.sendMessageButtonTapped(draftMessage)):
                let attachIds = state.upload.files.compactMap(\.serverId)
                
                guard !state.isSending,
                      !state.upload.isAnyFileUploading,
                      !draftMessage.text.isEmpty || !attachIds.isEmpty
                else { return .none }
                
                state.draftText = ""
                state.draftSnapshot = draftMessage.text
                state.isSending = true
                state.showUploadBox = false
                
                return .run { [chatId = state.chatId, message = draftMessage.text, attachIds] send in
                    try await qmsClient.sendMessage(chatId: chatId, message: message, attaches: attachIds)
                    await send(.internal(.messageSendSucceeded))
                } catch: { error, send in
                    await send(.internal(.messageSendError(error)))
                }
                
            case .view(.loadMoreTriggered):
                guard !state.isLoadingMore else { return .none }
                guard state.hasMoreOlderMessages else { return .none }
                guard (state.chat?.totalCount ?? defaultOffset) > abs(defaultOffset) else { return .none }
                state.isLoadingMore = true
                return .run { [id = state.chatId, chat = state.chat] send in
                    let lastMessageId = chat?.messages.first?.id ?? 0
                    let result = await Result { try await qmsClient.loadChat(id, lastMessageId, defaultOffset) }
                    await send(.internal(.chatLoaded(result, .older)))
                }
                
            case .internal(.messageSendSucceeded):
                state.upload.files = []
                // Re-pull the chat right away: the server copy of the sent
                // message arrives with its attachments, so image previews show
                // up without waiting for the next scene-active/notification
                // reload (chatLoaded also resets isSending).
                return .send(.internal(.loadChat))
                
            case let .internal(.messageSendError(error)):
                state.isSending = false
                state.draftText = state.draftSnapshot
                state.showUploadBox = !state.upload.files.isEmpty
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
                
            case .internal(.loadChat):
                return .run { [id = state.chatId] send in
                    let result = await Result { try await qmsClient.loadChat(id, 0, defaultOffset) }
                    await send(.internal(.chatLoaded(result, .latest)))
                }
                
            case let .internal(.chatLoaded(result, loadKind)):
                state.draftSnapshot = ""
                state.isSending = false
                state.isLoadingMore = false
                
                switch result {
                case let .success(chat):
                    let existingRemote = state.chat?.messages ?? []
                    let mergeResult = mergeRemoteMessages(
                        existing: existingRemote,
                        incoming: chat.messages,
                        loadKind: loadKind
                    )
                    
                    var mergedChat = chat
                    mergedChat.messages = mergeResult.messages
                    
                    state.messages = makeLocalMessages(
                        from: mergeResult.messages,
                        chat: mergedChat,
                        currentUserId: state.userSession!.userId
                    )
                    state.chat = mergedChat
                    
                    if mergeResult.messages.count >= chat.totalCount {
                        state.hasMoreOlderMessages = false
                    } else if loadKind == .older, mergeResult.uniqueIncomingCount == 0 {
                        state.hasMoreOlderMessages = false
                    } else {
                        state.hasMoreOlderMessages = true
                    }
                    
                case let .failure(error):
                    analyticsClient.capture(error)
                    state.alert = .somethingWentWrong
                }
                
                analyticsClient.reportFullyDisplayed()
                return .run { [userId = state.chat!.partnerId] send in
                    let ids = (try? result.get().id).map { [$0] } ?? []
                    await notificationsClient.removeNotifications(ids: ids)
                    await send(.delegate(.fullyRead(userId)))
                }
                
            case .binding:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        
        // Disabled until redesign
        // Analytics()
    }
    
    // MARK: - Shared Logic
    
    private struct RemoteMergeResult {
        let messages: [QMSMessage]
        let uniqueIncomingCount: Int
    }
    
    private func mergeRemoteMessages(
        existing: [QMSMessage],
        incoming: [QMSMessage],
        loadKind _: LoadKind
    ) -> RemoteMergeResult {
        let existingIds = Set(existing.map(\.id))
        var seenIncomingIds = Set<Int>()
        var uniqueIncomingCount = 0
        
        for message in incoming {
            if !existingIds.contains(message.id), seenIncomingIds.insert(message.id).inserted {
                uniqueIncomingCount += 1
            }
        }
        
        var messagesById = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        for message in incoming {
            messagesById[message.id] = message
        }
        
        let mergedMessages = messagesById.values.sorted {
            if $0.date == $1.date {
                return $0.id < $1.id
            }
            return $0.date < $1.date
        }
        
        return RemoteMergeResult(messages: mergedMessages, uniqueIncomingCount: uniqueIncomingCount)
    }
    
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
                text: remoteMessage.text,
                // Carry image URLs on the message value itself so previews do
                // not depend on when the row's dictionary closure was built —
                // the list row and the long-press menu always agree. Only
                // metadata-backed images qualify: the legacy download link is
                // Cloudflare-challenged and renders as black in Nuke (those
                // attachments stay file cards instead).
                attachments: remoteMessage.attachments.compactMap { attachment -> ExyteChat.Attachment? in
                    guard attachment.type == .image, let metadata = attachment.metadata else { return nil }
                    return ExyteChat.Attachment(
                        id: String(attachment.id),
                        thumbnail: metadata.url,
                        full: metadata.fullUrl ?? metadata.url,
                        type: .image
                    )
                }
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

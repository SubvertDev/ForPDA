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
import BBPanelFeature
import SharedUI
import TopicBuilder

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
        public var messages: [ExyteChat.Message] = []
        
        /// BB-code trees for each message, keyed by message id
        var nodes: [String: [UITopicType]] = [:]
        /// Non-image attachments for each message, keyed by message id
        var files: [String: [Models.Attachment]] = [:]
        
        var bbPanel = BBPanelFeature.State(for: .qms, supportsUpload: true)
        var textRange: NSRange?
        var isInputFocused = false
        var isBBPanelShown = false
        
        var hasMoreOlderMessages = true
        var isLoadingMore = false
        var isSending = false
        
        var draftText = ""
        var draftSnapshot = ""
        
        var attachmentIds: [Int] {
            bbPanel.existsFiles.compactMap(\.serverId)
        }
        
        var canSend: Bool {
            let hasText = !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return !isSending && !bbPanel.isUploading && (hasText || !attachmentIds.isEmpty)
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
        case bbPanel(BBPanelFeature.Action)
        
        case alert(PresentationAction<Alert>)
        public enum Alert {
            case ok
        }
        
        case view(View)
        public enum View {
            case onAppear
            case sendMessageButtonTapped
            case bbPanelButtonTapped
            case loadMoreTriggered
            case urlTapped(URL)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case loadChat
            case chatLoaded(Result<QMSChat, any Error>, LoadKind)
            case messageSent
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
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.notificationCenter) private var notificationCenter
    @Dependency(\.notificationsClient) private var notificationsClient
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Scope(\.bbPanel, action: \.bbPanel) {
            BBPanelFeature()
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case .alert, .delegate:
                return .none
                
            case .view(.bbPanelButtonTapped):
                state.isBBPanelShown.toggle()
                return .none
                
            case let .bbPanel(.delegate(.tagTapped(tag))):
                insertTag(tag, state: &state)
                state.isInputFocused = true
                return .none
                
            case .bbPanel:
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
                
            case .view(.sendMessageButtonTapped):
                guard state.canSend else { return .none }
                
                let message = state.draftText
                state.draftText = ""
                state.textRange = nil
                state.draftSnapshot = message
                state.isSending = true
                
                return .run { [chatId = state.chatId, attachments = state.attachmentIds] send in
                    try await qmsClient.sendMessage(chatId: chatId, message: message, attachments: attachments)
                    await send(.internal(.messageSent))
                } catch: { error, send in
                    await send(.internal(.messageSendError(error)))
                }
                
            case .internal(.messageSent):
                // Fresh panel drops already sent files from the upload box
                state.bbPanel = BBPanelFeature.State(for: .qms, supportsUpload: true)
                state.isBBPanelShown = false
                return .merge(
                    .send(.bbPanel(.view(.onAppear))),
                    .send(.internal(.loadChat))
                )
                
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
                    
                    for message in mergeResult.messages {
                        let id = String(message.id)
                        guard state.nodes[id] == nil else { continue }
                        // Attachments not referenced in text are shown separately as images/files,
                        // so builder gets only inline ones (otherwise it adds an extra spoiler with them)
                        let inline = message.inlineAttachmentIds
                        let inlineAttachments = message.attachments.filter { inline.contains($0.id) }
                        state.nodes[id] = message.text.isEmpty
                            ? []
                            : TopicNodeBuilder(text: message.text, attachments: inlineAttachments).build()
                        state.files[id] = message.attachments.filter { $0.type == .file && !inline.contains($0.id) }
                    }
                    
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
    ) -> [ExyteChat.Message] {
        var localMessages = remoteMessages.map { remoteMessage in
            let isCurrentUser = currentUserId == remoteMessage.senderId
            let user = User(
                id: String(remoteMessage.senderId),
                name: isCurrentUser ? "You" : chat.partnerName,
                avatarURL: isCurrentUser ? nil : chat.avatarUrl ?? Links.defaultQMSAvatar,
                isCurrentUser: isCurrentUser
            )
            
            // Images go to the chat's own media grid with fullscreen viewer
            let inline = remoteMessage.inlineAttachmentIds
            let images: [ExyteChat.Attachment] = remoteMessage.attachments.compactMap { attachment in
                guard attachment.type == .image,
                      !inline.contains(attachment.id),
                      let metadata = attachment.metadata else { return nil }
                return ExyteChat.Attachment(
                    id: String(attachment.id),
                    thumbnail: metadata.url,
                    full: metadata.fullUrl ?? metadata.url,
                    type: .image
                )
            }
            
            return ExyteChat.Message(
                id: String(remoteMessage.id),
                user: user,
                status: .none,
                createdAt: remoteMessage.date,
                text: remoteMessage.text,
                attachments: images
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

    // MARK: - BB Tags
    
    private func insertTag(_ tag: (String, String), state: inout State) {
        if let nsRange = state.textRange,
           let range = Range(nsRange, in: state.draftText),
           !state.draftText.isEmpty {
            if range.isEmpty {
                let location = nsRange.location + tag.0.utf16.count
                state.draftText.insert(contentsOf: "\(tag.0)\(tag.1)", at: range.lowerBound)
                state.textRange = NSRange(location: location, length: 0)
            } else {
                // Wrap selected text into the tag
                state.draftText.insert(contentsOf: tag.1, at: range.upperBound)
                state.draftText.insert(contentsOf: tag.0, at: range.lowerBound)
                state.textRange = NSRange(location: nsRange.location + tag.0.utf16.count, length: nsRange.length)
            }
        } else {
            state.draftText += "\(tag.0)\(tag.1)"
            state.textRange = NSRange(location: state.draftText.utf16.count - tag.1.utf16.count, length: 0)
        }
    }
}

// MARK: - Helpers

private extension QMSMessage {
    /// Ids of attachments that are already referenced in text via `[attachment="id:name"]`
    var inlineAttachmentIds: Set<Int> {
        guard text.contains("attachment") else { return [] }
        let regex = try? NSRegularExpression(pattern: #"\[attachment=(?:"|&quot;)?(\d+)"#, options: .caseInsensitive)
        let range = NSRange(text.startIndex..., in: text)
        let ids = regex?.matches(in: text, range: range).compactMap { match -> Int? in
            guard let idRange = Range(match.range(at: 1), in: text) else { return nil }
            return Int(text[idRange])
        } ?? []
        return Set(ids)
    }
}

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
    private let qmsChatMenuDismissDelay = Duration.milliseconds(350)
    
    // MARK: - Enums
    
    public enum LoadKind {
        case latest // initial/refresh
        case older  // pagination
    }
    
    private enum CancelID: Hashable {
        case deleteConfirmationDelay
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
        
        var isSelectingMessages = false
        var selectedMessageIds: Set<Int> = []
        var deletedMessageIds: Set<Int> = []
        var pendingDeleteMessageIds: [Int] = []
        var pendingDeleteCanDeleteForAll = false
        var isDeleteMessageConfirmationPresented = false
        var isDeletingMessage = false
        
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
        
        var selectableMessageIds: Set<Int> {
            if let chat {
                return Set(chat.messages.map(\.id))
            }
            return Set(messages.compactMap { Int($0.id) })
        }
        
        var areAllMessagesSelected: Bool {
            let selectable = selectableMessageIds
            return !selectable.isEmpty && selectable.isSubset(of: selectedMessageIds)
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
            case paperclipButtonTapped
            case bbButtonTapped
            case sendMessageButtonTapped(DraftMessage)
            case loadMoreTriggered
            case urlTapped(URL)
            case selectMessagesButtonTapped
            case selectMessageFromMenu(messageId: Int)
            case toggleMessageSelection(Int)
            case toggleSelectAllMessagesButtonTapped
            case cancelSelectionButtonTapped
            case deleteSelectedMessagesButtonTapped
            case deleteMessageTapped(messageId: Int, isOwnMessage: Bool)
            case deleteMessageConfirmed(forAll: Bool)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case loadChat
            case chatLoaded(Result<QMSChat, any Error>, LoadKind)
            case messageSendSucceeded
            case messageSendError(any Error)
            case showDeleteMessageConfirmation
            case messagesDeleted(deletedIds: [Int], error: (any Error)?)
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
                guard !state.isSelectingMessages,
                      !(state.showUploadBox && state.upload.isAnyFileUploading)
                else { return .none }
                
                state.showUploadBox.toggle()
                if state.showUploadBox {
                    state.showBBPanel = false
                }
                return .none
                
            case .view(.selectMessagesButtonTapped):
                guard !state.isDeletingMessage, !state.selectableMessageIds.isEmpty else { return .none }
                state.isSelectingMessages = true
                state.selectedMessageIds.removeAll()
                state.pendingDeleteMessageIds = []
                state.pendingDeleteCanDeleteForAll = false
                state.isDeleteMessageConfirmationPresented = false
                return .cancel(id: CancelID.deleteConfirmationDelay)
                
            case let .view(.selectMessageFromMenu(messageId)):
                guard !state.isDeletingMessage,
                      state.selectableMessageIds.contains(messageId)
                else { return .none }
                state.isSelectingMessages = true
                state.selectedMessageIds = [messageId]
                state.pendingDeleteMessageIds = []
                state.pendingDeleteCanDeleteForAll = false
                state.isDeleteMessageConfirmationPresented = false
                return .cancel(id: CancelID.deleteConfirmationDelay)
                
            case let .view(.toggleMessageSelection(messageId)):
                guard state.isSelectingMessages,
                      !state.isDeletingMessage,
                      state.selectableMessageIds.contains(messageId)
                else { return .none }
                if state.selectedMessageIds.contains(messageId) {
                    state.selectedMessageIds.remove(messageId)
                } else {
                    state.selectedMessageIds.insert(messageId)
                }
                return .none
                
            case .view(.toggleSelectAllMessagesButtonTapped):
                guard state.isSelectingMessages, !state.isDeletingMessage else { return .none }
                let selectable = state.selectableMessageIds
                guard !selectable.isEmpty else { return .none }
                if selectable.isSubset(of: state.selectedMessageIds) {
                    state.selectedMessageIds.removeAll()
                } else {
                    state.selectedMessageIds = selectable
                }
                return .none
                
            case .view(.cancelSelectionButtonTapped):
                guard !state.isDeletingMessage else { return .none }
                exitMessageSelection(&state)
                return .cancel(id: CancelID.deleteConfirmationDelay)
                
            case .view(.deleteSelectedMessagesButtonTapped):
                guard state.isSelectingMessages, !state.isDeletingMessage else { return .none }
                let selection = resolvePendingDeleteSelection(
                    selectedIds: state.selectedMessageIds,
                    chat: state.chat,
                    messages: state.messages,
                    currentUserId: state.userSession?.userId
                )
                guard !selection.messageIds.isEmpty else {
                    state.selectedMessageIds.removeAll()
                    return .none
                }
                state.pendingDeleteMessageIds = selection.messageIds
                state.pendingDeleteCanDeleteForAll = selection.canDeleteForAll
                state.isDeleteMessageConfirmationPresented = true
                return .cancel(id: CancelID.deleteConfirmationDelay)
                
            case let .view(.deleteMessageTapped(messageId, isOwnMessage)):
                guard !state.isDeletingMessage else { return .none }
                state.pendingDeleteMessageIds = [messageId]
                state.pendingDeleteCanDeleteForAll = isOwnMessage
                state.isDeleteMessageConfirmationPresented = false
                return .run { send in
                    do {
                        try await Task.sleep(for: qmsChatMenuDismissDelay)
                        await send(.internal(.showDeleteMessageConfirmation))
                    } catch is CancellationError {
                        return
                    }
                }
                .cancellable(id: CancelID.deleteConfirmationDelay, cancelInFlight: true)
                
            case let .view(.deleteMessageConfirmed(forAll)):
                let messageIds = state.pendingDeleteMessageIds
                guard !messageIds.isEmpty,
                      !state.isDeletingMessage,
                      !forAll || state.pendingDeleteCanDeleteForAll
                else { return .none }
                state.pendingDeleteMessageIds = []
                state.pendingDeleteCanDeleteForAll = false
                state.isDeleteMessageConfirmationPresented = false
                state.isDeletingMessage = true
                return .merge([
                    .cancel(id: CancelID.deleteConfirmationDelay),
                    .run { [chatId = state.chatId] send in
                        var deletedIds: [Int] = []
                        var firstError: (any Error)?
                        for messageId in messageIds {
                            if Task.isCancelled { break }
                            do {
                                _ = try await qmsClient.deleteMessage(chatId, messageId, forAll)
                                deletedIds.append(messageId)
                            } catch is CancellationError {
                                break
                            } catch {
                                if firstError == nil {
                                    firstError = error
                                }
                            }
                        }
                        let completedIds = deletedIds
                        let failure = firstError
                        await send(.internal(.messagesDeleted(deletedIds: completedIds, error: failure)))
                    }
                ])
                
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
                
                guard !state.isSelectingMessages,
                      !state.isSending,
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
                
            case .internal(.showDeleteMessageConfirmation):
                guard !state.pendingDeleteMessageIds.isEmpty,
                      !state.isDeletingMessage,
                      !state.isSelectingMessages
                else { return .none }
                state.isDeleteMessageConfirmationPresented = true
                return .none
                
            case let .internal(.messagesDeleted(deletedIds, error)):
                state.isDeletingMessage = false
                let deletedSet = Set(deletedIds)
                if !deletedSet.isEmpty {
                    state.deletedMessageIds.formUnion(deletedSet)
                    if var chat = state.chat {
                        chat.messages.removeAll { deletedSet.contains($0.id) }
                        state.chat = chat
                    }
                    let deletedStringIds = Set(deletedSet.map(String.init))
                    state.messages.removeAll { deletedStringIds.contains($0.id) }
                    state.selectedMessageIds.subtract(deletedSet)
                }
                
                if let error {
                    if state.isSelectingMessages,
                       state.selectedMessageIds.isEmpty || state.selectableMessageIds.isEmpty {
                        exitMessageSelection(&state)
                    }
                    state.alert = .somethingWentWrong
                    analyticsClient.capture(error)
                    return deletedSet.isEmpty ? .none : .send(.internal(.loadChat))
                }
                
                if state.isSelectingMessages {
                    exitMessageSelection(&state)
                }
                return deletedSet.isEmpty ? .none : .send(.internal(.loadChat))
                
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
                    let incomingRemote = chat.messages.filter { !state.deletedMessageIds.contains($0.id) }
                    let mergeResult = mergeRemoteMessages(
                        existing: existingRemote.filter { !state.deletedMessageIds.contains($0.id) },
                        incoming: incomingRemote,
                        loadKind: loadKind
                    )
                    
                    var mergedChat = chat
                    mergedChat.messages = mergeResult.messages
                    
                    // Statuses are derived from unreadCount, and an older
                    // page re-fetches it — the server may have already
                    // cleared unread since the last full load, which would
                    // flip statuses of rendered rows (forcing a re-measure)
                    // exactly while the user scrolls up. Older-page merges
                    // reuse the stored value instead.
                    let unreadCount = loadKind == .older
                        ? state.chat?.unreadCount ?? chat.unreadCount
                        : chat.unreadCount
                    state.messages = makeLocalMessages(
                        from: mergeResult.messages,
                        chat: mergedChat,
                        unreadCount: unreadCount,
                        currentUserId: state.userSession!.userId
                    )
                    state.chat = mergedChat
                    
                    if state.isSelectingMessages {
                        let validIds = Set(mergeResult.messages.map(\.id))
                        state.selectedMessageIds.formIntersection(validIds)
                        if validIds.isEmpty, !state.isDeletingMessage {
                            exitMessageSelection(&state)
                        }
                    }
                    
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
    
    private struct PendingDeleteSelection {
        let messageIds: [Int]
        let canDeleteForAll: Bool
    }
    
    private func exitMessageSelection(_ state: inout State) {
        state.isSelectingMessages = false
        state.selectedMessageIds.removeAll()
        state.pendingDeleteMessageIds = []
        state.pendingDeleteCanDeleteForAll = false
        state.isDeleteMessageConfirmationPresented = false
    }
    
    private func resolvePendingDeleteSelection(
        selectedIds: Set<Int>,
        chat: QMSChat?,
        messages: [Message],
        currentUserId: Int?
    ) -> PendingDeleteSelection {
        guard !selectedIds.isEmpty else {
            return PendingDeleteSelection(messageIds: [], canDeleteForAll: false)
        }
        
        if let chat {
            let matching = chat.messages.filter { selectedIds.contains($0.id) }
            guard !matching.isEmpty else {
                return PendingDeleteSelection(messageIds: [], canDeleteForAll: false)
            }
            let canDeleteForAll: Bool
            if let currentUserId {
                canDeleteForAll = matching.allSatisfy { $0.senderId == currentUserId }
            } else {
                canDeleteForAll = false
            }
            return PendingDeleteSelection(
                messageIds: matching.map(\.id),
                canDeleteForAll: canDeleteForAll
            )
        }
        
        let matchingLocal = messages.compactMap { message -> (id: Int, isOwn: Bool)? in
            guard let id = Int(message.id), selectedIds.contains(id) else { return nil }
            return (id, message.user.isCurrentUser)
        }
        guard !matchingLocal.isEmpty else {
            return PendingDeleteSelection(messageIds: [], canDeleteForAll: false)
        }
        return PendingDeleteSelection(
            messageIds: matchingLocal.map { $0.id },
            canDeleteForAll: matchingLocal.allSatisfy { $0.isOwn }
        )
    }
    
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
        // Prefer the copies already rendered: an older page re-sending a
        // boundary message must not regress its attachments or text, or the
        // row would be reconfigured — and re-measured — in the middle of a
        // scroll, which the list shows as a jump. New ids are still added.
        for message in incoming where messagesById[message.id] == nil {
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
        unreadCount: Int,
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
        
        for index in localMessages.indices.suffix(unreadCount) {
            guard localMessages[index].user.isCurrentUser else { continue }
            localMessages[index].status = .sent
        }
        
        return localMessages
    }
    }

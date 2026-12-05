//
//  QMSListFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 17.11.2024.
//

import CreateChatFeature
import ComposableArchitecture
import Foundation
import Models
import QMSClient
import NotificationsClient
import AnalyticsClient

@Reducer
public struct QMSListFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Enums
    
    public enum ViewState: Equatable {
        case loaded(QMSList)
        case loading
        case empty
        case error
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents var alert: AlertState<Action.Alert>?
        @Presents var createChat: CreateChatFeature.State?
        var viewState: ViewState
        public var qms: QMSList?
        var goTo: Int?
        var didHandleGoTo = false
        /// Partners whose dialogs are shown, by user id so it survives list reordering
        var expandedUserIds: Set<Int> = []
        var pendingUserLoads: [Int: Int] = [:]
        
        public init(
            viewState: ViewState = .loading,
            goTo: Int? = nil
        ) {
            self.viewState = viewState
            self.goTo = goTo
        }
    }
    
    // MARK: - Action
    
    public enum Action: BindableAction, ViewAction {
        case binding(BindingAction<State>)
        
        case view(View)
        public enum View {
            public enum UserContextMenu {
                case createChatButtonTapped
                case userProfileButtonTapped
                case profileLinkButtonTapped
                case addToBlacklistButtonTapped
                case deleteAllChatsButtonTapped
            }
            
            public enum ChatContextMenu {
                case markAsReadButtonTapped
                case deleteChatButtonTapped
            }
            
            case onAppear
            case onRefresh
            case userRowTapped(Int)
            case userExpansionChanged(Int, Bool)
            case userContextMenu(UserContextMenu, QMSUser)
            case chatRowTapped(Int)
            case chatContextMenu(ChatContextMenu, Int, Int) // ChatID, UserID
            case createChatButtonTapped(user: QMSUser?)
            case tryAgainButtonTapped
        }
        
        case createChat(PresentationAction<CreateChatFeature.Action>)
        case alert(PresentationAction<Alert>)
        public enum Alert: Equatable {
            case confirmDeleteChat(chatId: Int, userId: Int)
            case confirmDeleteAllChats(userId: Int)
            case cancel
        }
        
        case `internal`(Internal)
        public enum Internal {
            case loadQMS
            case loadQMSAfterChatCreated(userId: Int)
            case qmsLoaded(Result<Void, any Error>)
            case listUpdated(QMSList)
            case loadUser(_ id: Int)
            case userLoaded(userId: Int, Result<Void, any Error>)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case openQMSChat(Int)
            case openProfile(Int)
        }
    }
    
    // MARK: - Dependency
    
    @Dependency(\.notificationsClient) private var notificationsClient
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.qmsClient) private var qmsClient
    @Dependency(\.qmsListStore) private var qmsListStore
    
    private enum CancelID: Hashable {
        case observe
        case unread
    }
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce<State, Action> { state, action in
            switch action {
                
                // MARK: - Binding
                
            case .binding:
                return .none

            case let .alert(.presented(.confirmDeleteChat(chatId: chatId, userId: userId))):
                return .run { send in
                    let _ = try await qmsClient.deleteChat(chatId: chatId)
                    await send(.internal(.loadUser(userId)))
                }
                
            case let .alert(.presented(.confirmDeleteAllChats(userId: userId))):
                return .run { send in
                    let _ = try await qmsClient.deleteAllChats(userId: userId)
                    await send(.internal(.loadUser(userId)))
                }

            case .alert:
                return .none
                
                // MARK: - View
                
            case .view(.onAppear):
                // onAppear fires again when returning from a chat, long-running effects are restarted, not duplicated
                return .merge(
                    .run { send in
                        for await list in await qmsListStore.observe() {
                            await send(.internal(.listUpdated(list)))
                        }
                    }
                    .cancellable(id: CancelID.observe, cancelInFlight: true),
                    
                    .send(.internal(.loadQMS)),
                    
                    .run { send in
                        for await unread in notificationsClient.unreadPublisher().values.dropFirst() {
                            guard unread.qmsUnreadCount > 0 else { continue }
                            await send(.internal(.loadQMS))
                        }
                    }
                    .cancellable(id: CancelID.unread, cancelInFlight: true)
                )
                
            case .view(.onRefresh):
                return .run { send in
                    let result = await Result { try await qmsListStore.sync() }
                    await send(.internal(.qmsLoaded(result)))
                }
                
            case let .view(.userRowTapped(userId)):
                let isExpanded = state.expandedUserIds.contains(userId)
                return .send(.view(.userExpansionChanged(userId, !isExpanded)))
                
            case let .view(.userExpansionChanged(userId, isExpanded)):
                if isExpanded {
                    state.expandedUserIds.insert(userId)
                    // Dialogs are refreshed on every expand, cached ones are shown meanwhile
                    return userId == 0 ? .none : .send(.internal(.loadUser(userId)))
                } else {
                    state.expandedUserIds.remove(userId)
                    return .none
                }
                
            case let .view(.userContextMenu(userContextAction, user)):
                switch userContextAction {
                case .createChatButtonTapped:
                    state.createChat = CreateChatFeature.State(userId: user.id, username: user.name)
                case .userProfileButtonTapped:
                    return .send(.delegate(.openProfile(user.id)))
                case .profileLinkButtonTapped:
                    break
                case .addToBlacklistButtonTapped:
                    break
                case .deleteAllChatsButtonTapped:
                    state.alert = .deleteAllChatsConfirmation(userId: user.id)
                }
                return .none
                
            case let .view(.chatRowTapped(id)):
                return .send(.delegate(.openQMSChat(id)))
                
            case let .view(.chatContextMenu(chatContextAction, chatId, userId)):
                switch chatContextAction {
                case .markAsReadButtonTapped:
                    break
                case .deleteChatButtonTapped:
                    state.alert = .deleteChatConfirmation(chatId: chatId, userId: userId)
                }
                return .none
                
            case let .view(.createChatButtonTapped(user)):
                state.createChat = CreateChatFeature.State(userId: user?.id, username: user?.name)
                return .none
                
            case .view(.tryAgainButtonTapped):
                state.viewState = .loading
                return .send(.internal(.loadQMS))
                
                // MARK: - Destinations
                
            case let .createChat(.presented(.delegate(.chatCreated(userId: userId)))):
                guard let qms = state.qms else { return .none }
                if qms.users.contains(where: { $0.userId == userId }) {
                    return .run { send in
                        await send(.internal(.loadUser(userId)))
                    }
                } else {
                    return .send(.internal(.loadQMSAfterChatCreated(userId: userId)))
                }
                
            case .createChat:
                return .none
                
                // MARK: - Internal
                
            case .internal(.loadQMS):
                return .run { send in
                    let result = await Result { try await qmsListStore.sync() }
                    await send(.internal(.qmsLoaded(result)))
                }

            case let .internal(.loadQMSAfterChatCreated(userId)):
                return .run { send in
                    let result = await Result { try await qmsListStore.sync() }
                    await send(.internal(.qmsLoaded(result)))
                    guard case .success = result else { return }
                    await send(.internal(.loadUser(userId)))
                }
                
            case let .internal(.qmsLoaded(result)):
                if case let .failure(error) = result {
                    analyticsClient.capture(error)
                    // Cached list stays on screen if refresh failed
                    if state.qms == nil {
                        state.viewState = .error
                    }
                }
                analyticsClient.reportFullyDisplayed()
                return .none
                
            case let .internal(.listUpdated(qms)):
                state.qms = qms
                state.viewState = qms.users.isEmpty ? .empty : .loaded(qms)
                
                if !state.didHandleGoTo, let goTo = state.goTo, qms.users.contains(where: { $0.id == goTo }) {
                    state.didHandleGoTo = true
                    return .send(.view(.userExpansionChanged(goTo, true)))
                }
                return .none
                
            case let .internal(.loadUser(userId)):
                state.pendingUserLoads[userId, default: 0] += 1
                return .run { send in
                    let result = await Result { try await qmsListStore.loadDialogs(userId: userId) }
                    await send(.internal(.userLoaded(userId: userId, result)))
                }
                
            case let .internal(.userLoaded(userId, result)):
                if let pendingLoads = state.pendingUserLoads[userId], pendingLoads > 1 {
                    state.pendingUserLoads[userId] = pendingLoads - 1
                } else {
                    state.pendingUserLoads.removeValue(forKey: userId)
                }
                // Failure of one partner's dialogs doesn't break the whole list
                if case let .failure(error) = result {
                    analyticsClient.capture(error)
                }
                return .none
                
                // MARK: - Delegate
                
            case .delegate:
                return .none
            }
        }
        .ifLet(\.$createChat, action: \.createChat) {
            CreateChatFeature()
        }
        .ifLet(\.$alert, action: \.alert)
        
        Analytics()
    }
}

// MARK: - Alert Extensions

private extension AlertState where Action == QMSListFeature.Action.Alert {
    static func deleteChatConfirmation(chatId: Int, userId: Int) -> Self {
        AlertState {
            TextState("Delete chat?")
        } actions: {
            ButtonState(role: .destructive, action: .confirmDeleteChat(chatId: chatId, userId: userId)) {
                TextState("Delete", bundle: .module)
            }
            ButtonState(role: .cancel, action: .cancel) {
                TextState("Cancel", bundle: .module)
            }
        } message: {
            TextState("This action cannot be undone", bundle: .module)
        }
    }
    
    static func deleteAllChatsConfirmation(userId: Int) -> Self {
        AlertState {
            TextState("Delete all chats?")
        } actions: {
            ButtonState(role: .destructive, action: .confirmDeleteAllChats(userId: userId)) {
                TextState("Delete", bundle: .module)
            }
            ButtonState(role: .cancel, action: .cancel) {
                TextState("Cancel", bundle: .module)
            }
        } message: {
            TextState("This action cannot be undone", bundle: .module)
        }
    }
}

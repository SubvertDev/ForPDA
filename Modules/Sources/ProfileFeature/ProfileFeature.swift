//
//  ProfileFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 02.08.2024.
//

import Foundation
import ComposableArchitecture
import APIClient
import PersistenceKeys
import Models
import SharedUI
import AnalyticsClient
import ToastClient
import NotificationsClient
import FormFeature
import ReputationChangeFeature
import CreateChatFeature
import CacheClient
import UserPunishmentFeature
import TopicBuilder

@Reducer
public struct ProfileFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Localizations
    
    private enum Localization {
        static let noteAdded = LocalizedStringResource("Note added", bundle: .module)
        static let profileUpdated = LocalizedStringResource("Profile updated", bundle: .module)
        static let profileUpdateError = LocalizedStringResource("Profile update error", bundle: .module)
        static let punishmentApplied = LocalizedStringResource("Punishment applied", bundle: .module)
    }
    
    // MARK: - Destinations
    
    @Reducer
    public enum Destination {
        case note(FormFeature)
        case punish(UserPunishmentFeature)
        case editProfile(EditFeature)
        case createChat(CreateChatFeature)
        case changeReputation(ReputationChangeFeature)
        
        case cancelPunishment
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents public var destination: Destination.State?
        @Shared(.userSession) public var userSession: UserSession?
        public var userSessionGroup: User.Group?
        
        public let userId: Int?
        public var isLoading: Bool
        public var user: User?
        var messageBadgeCount = 0
        
        var aboutMe: [UITopicType] = []
        var signature: [UITopicType] = []
        
        var cancelPunishmentReason = ""
        var isPunishmentCancelable = false
        
        public var shouldShowToolbarButtons: Bool {
            return userSession != nil && user?.id == userSession?.userId
        }
        
        public var shouldShowOpenChatButton: Bool {
            return userSession != nil && user?.id != userSession?.userId
        }
        
        var isUserSessionHasModerationGroup: Bool {
            return userSessionGroup == .admin
                || userSessionGroup == .supermoderator
                || userSessionGroup == .moderator
                || userSessionGroup == .moderatorHelper
                || userSessionGroup == .moderatorSchool
        }
        
        
        public init(
            userId: Int? = nil,
            isLoading: Bool = true,
            user: User? = nil
        ) {
            self.userId = userId
            self.isLoading = isLoading
            self.user = user
        }
    }
    
    // MARK: - Action
    
    public enum Action: ViewAction, BindableAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)

        case view(View)
        public enum View {
            case onAppear
            case chatButtonTapped
            case reputationButtonTapped
            case searchTopicsButtonTapped
            case searchRepliesButtonTapped
            case deviceButtonTapped(String)
            case curatedTopicButtonTapped(Int)
            case cancelPunishmentButtonTapped
            case deeplinkTapped(URL, ProfileDeeplinkType)
            
            case contextMenu(ProfileContextMenuAction)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case userResponse(Result<User, any Error>)
            case updateUserSessionGroup(User.Group)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case openChat(Int)
            case openDevice(String)
            case openTopic(Int)
            case openReputation(Int)
            case openSearch(SearchResult)
            case handleUrl(URL)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.apiClient) private var apiClient
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.cacheClient) private var cacheClient
    @Dependency(\.notificationCenter) private var notificationCenter
    @Dependency(\.notificationsClient) private var notificationsClient
    @Dependency(\.toastClient) private var toastClient
    @Dependency(\.dismiss) private var dismiss
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Reduce<State, Action> { state, action in
            switch action {
            case .view(.onAppear):
                let userId = state.userId == nil ? state.userSession?.userId : state.userId
                guard let userId else {
                    analyticsClient.reportFullyDisplayed()
                    return .none
                }
                return .merge(
                    .run { send in
                        for try await user in try await apiClient.getUser(userId, .cacheAndLoad) {
                            await send(.internal(.userResponse(.success(user))))
                        }
                    } catch: { error, send in
                        await send(.internal(.userResponse(.failure(error))))
                    },
                    .run { [session = state.userSession] send in
                        if let session, let user = cacheClient.getUser(session.userId) {
                            await send(.internal(.updateUserSessionGroup(user.group)))
                        }
                    },
                    .run { send in
                        // TODO: Нужно ли теперь это здесь?
                        let unread = try await apiClient.getUnread(type: .all)
                        await notificationsClient.showUnreadNotifications(unread)
                    },
                )
                
            case .view(.chatButtonTapped):
                guard let user = state.user else { return .none }
                if let chatCount = user.qmsMessages, chatCount > 0 {
                    return .send(.delegate(.openChat(user.id)))
                } else {
                    state.destination = .createChat(CreateChatFeature.State(userId: user.id, username: user.nickname))
                    return .none
                }
                
            case let .view(.deviceButtonTapped(tag)):
                return .send(.delegate(.openDevice(tag)))
                
            case .view(.reputationButtonTapped):
                let userId = state.userId == nil ? state.userSession?.userId : state.userId
                guard let userId else { return .none }
                return .send(.delegate(.openReputation(userId)))
                
            case let .view(.curatedTopicButtonTapped(id)):
                return .send(.delegate(.openTopic(id)))
                
            case .view(.searchTopicsButtonTapped):
                let userId = state.userId == nil ? state.userSession?.userId : state.userId
                guard let userId else { return .none }
                return .send(.delegate(.openSearch(SearchResult(
                    on: .profile(.topics),
                    author: .id(userId),
                    text: "",
                    sort: .dateDescSort
                ))))
                
            case .view(.searchRepliesButtonTapped):
                let userId = state.userId == nil ? state.userSession?.userId : state.userId
                guard let userId else { return .none }
                return .send(.delegate(.openSearch(SearchResult(
                    on: .profile(.posts),
                    author: .id(userId),
                    text: "",
                    sort: .dateDescSort
                ))))
                
            case .view(.cancelPunishmentButtonTapped):
                guard let user = state.user else { return .none }
                return .run { [reason = state.cancelPunishmentReason] send in
                    let status = try await apiClient.cancelUserPunishment(user.id, reason)
                    await toastClient.showToast(status ? .actionCompleted : .whoopsSomethingWentWrong)
                    await send(.view(.onAppear))
                }
                
            case let .view(.contextMenu(action)):
                guard let user = state.user else { return .none }
                switch action {
                case .edit:
                    state.destination = .editProfile(EditFeature.State(user: user))
                    
                case .punish:
                    state.destination = .punish(UserPunishmentFeature.State(userId: user.id, target: .profile))
                    
                case .addNotice:
                    state.destination = .note(FormFeature.State(type: .note(userId: user.id)))
                    
                case .cancelPunishment:
                    state.destination = .cancelPunishment
                    
                case .changeReputation:
                    state.destination = .changeReputation(ReputationChangeFeature.State(
                        userId: user.id,
                        username: user.nickname,
                        content: .profile
                    ))
                }
                return .none
                
            case .view(.deeplinkTapped(let url, _)):
                return .send(.delegate(.handleUrl(url)))
                
            case .internal(.userResponse(.success(let user))):
                var user = user
                user.devDBdevices.removeAll(where: { $0.name.isEmpty })
                user.devDBdevices.sort(by: { $0.main && !$1.main })
                
                if let aboutMe = user.aboutMe, !aboutMe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    state.aboutMe = TopicNodeBuilder(text: aboutMe, attachments: []).build()
                }
                if let signature = user.signature, !signature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    state.signature = TopicNodeBuilder(text: "[size=2]\(signature)[/size]", attachments: []).build()
                }
                
                state.user = user
                state.isPunishmentCancelable = user.warningLogs.contains(where: { $0.canBeCanceled })
                state.isLoading = false
                analyticsClient.reportFullyDisplayed()
                return .none
                
            case .internal(.userResponse(.failure(let error))):
                state.isLoading = false
                print(error, #line)
                analyticsClient.reportFullyDisplayed()
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }
                
//            case let .internal(.updateBadgeCounts(unread)):
//                state.qmsBadgeCount = unread.qmsUnreadCount
//                state.mentionsBadgeCount = unread.mentionsUnreadCount
//                return .none
                
            case let .internal(.updateUserSessionGroup(group)):
                state.userSessionGroup = group
                return .none
                
            case .destination(.presented(.note(.delegate(.formSent(.note))))):
                return .run { send in
                    await toastClient.showToast(ToastMessage(text: Localization.noteAdded))
                    await send(.view(.onAppear))
                }
                
            case .destination(.presented(.punish(.delegate(.punishmentApplied)))):
                return .run { send in
                    await toastClient.showToast(ToastMessage(text: Localization.punishmentApplied, haptic: .success))
                    await send(.view(.onAppear))
                }
                
            case .destination(.presented(.editProfile(.delegate(.profileUpdated(let status))))):
                return .run { send in
                    await toastClient.showToast(ToastMessage(
                        text: status ? Localization.profileUpdated : Localization.profileUpdateError,
                        haptic: status ? .success : .error
                    ))
                    await send(.view(.onAppear))
                }
                
            case .delegate, .binding, .destination:
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination)
        
        Analytics()
    }
    
    // MARK: - Shared Logic
    }

extension ProfileFeature.Destination.State: Equatable {}

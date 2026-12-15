//
//  AppFeature.swift
//
//
//  Created by Ilia Lubianoi on 09.04.2024.
//

import SwiftUI
import ComposableArchitecture
import DeeplinkHandler
import ArticlesListFeature
import ArticleFeature
import BookmarksFeature
import ForumsListFeature
import ForumFeature
import TopicFeature
import AnnouncementFeature
import FavoritesRootFeature
import FavoritesFeature
import HistoryFeature
import AuthFeature
import ProfileFeature
import QMSListFeature
import QMSFeature
import ReputationFeature
import SettingsFeature
import NotificationsFeature
import DeveloperFeature
import APIClient
import Models
import TCAExtensions
import BackgroundTasks
import LoggerClient
import NotificationsClient
import ToastClient
import Combine
import SearchResultFeature
import CacheClient
import DeviceSpecificationsFeature
import DeviceTypeFeature
import MoreFeature
import TicketsListFeature
import TicketFeature
import ForumEventLogFeature
import LogStoreFeature
import OSLog
import HapticClient
import AnalyticsClient

@Reducer
public struct AppFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Localizations
    
    public enum Localization {
        static let connecting = LocalizedStringResource("Connecting...", bundle: .module)
        static let noInternetConnection = LocalizedStringResource("No internet connection", bundle: .module)
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        public var appDelegate: AppDelegateFeature.State
        
        public var articlesTab:  StackTab.State
        public var favoritesTab: StackTab.State
        public var forumTab:     StackTab.State
        public var bookmarksTab: StackTab.State
        public var moreTab:      StackTab.State
        
        @Presents public var logStore: LogStoreFeature.State?
        @Presents public var alert: AlertState<Never>?
        
        @Shared(.userSession) public var userSession: UserSession?
        @Shared(.appSettings) public var appSettings: AppSettings
        @Shared(.appStorage("showConnectionState")) var showConnectionState = false
        
        public var selectedTab: AppTab
        public var previousTab: AppTab
        public var showTabBar: Bool
        public var toastMessage: ToastMessage?
        
        public var favoritesBadges = 0
        public var profileBadges = 0
        
        public var isAuthorized: Bool {
            return userSession != nil
        }
        
        public var notificationsId: String {
            let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
            return identifiers?.first ?? ""
        }
        
        public var connectionState: APIConnectionState?
        public var isNetworkOnline = true
        
        public init(
            appDelegate: AppDelegateFeature.State = AppDelegateFeature.State(),
            articlesTab: StackTab.State = StackTab.State(root: .articles(.articlesList(ArticlesListFeature.State()))),
            favoritesTab: StackTab.State = StackTab.State(root: .favorites(FavoritesFeature.State())),
            forumTab: StackTab.State = StackTab.State(root: .forum(.forumList(ForumsListFeature.State()))),
            bookmarksTab: StackTab.State = StackTab.State(root: .more(.bookmarks(BookmarksFeature.State()))),
            moreTab: StackTab.State = StackTab.State(root: .more(.more(MoreFeature.State()))),
            alert: AlertState<Never>? = nil,
            selectedTab: AppTab = .articles,
            previousTab: AppTab = .articles,
            isShowingTabBar: Bool = true,
            toastMessage: ToastMessage? = nil
        ) {
            self.appDelegate = appDelegate
            
            self.articlesTab = articlesTab
            self.favoritesTab = favoritesTab
            self.forumTab = forumTab
            self.bookmarksTab = bookmarksTab
            self.moreTab = moreTab
            
            self.alert = alert
            
            self.selectedTab = selectedTab
            self.previousTab = previousTab
            self.showTabBar = isShowingTabBar
            
            self.toastMessage = toastMessage
            
            self.selectedTab = _appSettings.startPage.wrappedValue
        }
    }
    
    // MARK: - Action
    
    public enum Action: BindableAction {
        case onAppear
        case onShake
        
        case appDelegate(AppDelegateFeature.Action)
        
        case articlesTab(StackTab.Action)
        case favoritesTab(StackTab.Action)
        case forumTab(StackTab.Action)
        case bookmarksTab(StackTab.Action)
        case moreTab(StackTab.Action)
        
        case logStore(PresentationAction<LogStoreFeature.Action>)
        case alert(PresentationAction<Never>)
        
        case binding(BindingAction<State>) // For Toast
        case didSelectTab(AppTab)
        case deeplink(URL)
        case scenePhaseDidChange(from: ScenePhase, to: ScenePhase)
        case registerBackgroundTask
        case backgroundTaskInvoked
        case didFinishToastAnimation
        case updateBadges(Unread)
        
        case connectionStateChanged(APIConnectionState)
        case networkStateChanged(Bool)
        case receivedNotification(String)
        
        case userDidLogin(userId: Int)
        case userDidLogout
        
        case _showToast(ToastMessage)
        case _showErrorToast
        case _failedToConnect(any Error)
    }
    
    // MARK: - CancelID
    
    enum CancelID {
        case showToast
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.logger[.app])         private var logger
    @Dependency(\.apiClient)            private var apiClient
    @Dependency(\.cacheClient)          private var cacheClient
    @Dependency(\.toastClient)          private var toastClient
    @Dependency(\.hapticClient)         private var hapticClient
    @Dependency(\.analyticsClient)      private var analyticsClient
    @Dependency(\.notificationCenter)   private var notificationCenter
    @Dependency(\.notificationsClient)  private var notificationsClient
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Scope(\.appDelegate, action: \.appDelegate) {
            AppDelegateFeature()
        }
        
        Scope(\.articlesTab, action: \.articlesTab) {
            StackTab()
        }
        
        Scope(\.favoritesTab, action: \.favoritesTab) {
            StackTab()
        }
        
        Scope(\.forumTab, action: \.forumTab) {
            StackTab()
        }
        
        Scope(\.bookmarksTab, action: \.bookmarksTab) {
            StackTab()
        }
        
        Scope(\.moreTab, action: \.moreTab) {
            StackTab()
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case .onAppear:
                return .merge(
                    .run { [userSession = state.$userSession] send in
                        for await session in userSession.publisher.values.dropFirst() {
                            notificationCenter.post(name: .favoritesUpdated, object: nil)
                            if let session {
                                await send(.userDidLogin(userId: session.userId))
                            } else {
                                await send(.userDidLogout)
                            }
                        }
                    },
                    
                    .run { send in
                        do {
                            await apiClient.setLogResponses(.none)
                            try await apiClient.connect(inBackground: false)
                        } catch {
                            await send(._failedToConnect(error))
                        }
                    },
                    
                    .run { send in
                        for await state in apiClient.connectionState() {
                            await send(.connectionStateChanged(state))
                        }
                    },
                    
                    .run { send in
                        for await notification in apiClient.notificationStream() {
                            await send(.receivedNotification(notification))
                        }
                    },
                    
                    .run { send in
                        for await unread in notificationsClient.unreadPublisher().values {
                            await send(.updateBadges(unread))
                        }
                    },
                    
                    .run { send in
                        for await toast in toastClient.queue() {
                            await send(._showToast(toast))
                        }
                    }
                )
                
            case let .connectionStateChanged(connectionState):
                state.connectionState = connectionState
                // switch connectionState {
                // case .ready:
                //     state.toastMessage = nil
                // case .connecting:
                //     state.toastMessage = ToastMessage(
                //         text: Localization.connecting,
                //         duration: 999_999_999,
                //         priority: .high
                //     )
                // case .disconnected:
                //     if !state.isNetworkOnline {
                //         state.toastMessage = ToastMessage(
                //             text: Localization.noInternetConnection,
                //             isError: true,
                //             duration: 999_999_999,
                //             priority: .high
                //         )
                //     }
                // }
                return .none
                
            case .networkStateChanged(_):
                // let noInternet = ToastMessage(
                //     text: Localization.noInternetConnection,
                //     isError: true,
                //     duration: 999_999_999,
                //     priority: .high
                // )
                // state.toastMessage = networkState ? nil : noInternet
                // state.isNetworkOnline = networkState
                return .none
                
            case let .receivedNotification(notification):
                return .run { _ in
                    let isProcessed = await notificationsClient.processNotification(notification)
                    if isProcessed {
                        let unread = try await apiClient.getUnread(type: .all)
                        await notificationsClient.showUnreadNotifications(unread)
                    }
                }
                
            case .onShake:
                #if DEBUG
                state.logStore = LogStoreFeature.State()
                #endif
                return .none
                
            case let .logStore(.presented(.view(.openTopic(id)))):
                openFromLogStore(.forum(.topic(TopicFeature.State(topicId: id))), state: &state)
                return .none

            case let .logStore(.presented(.view(.openArticle(id)))):
                let article = ArticleFeature.State(articlePreview: .innerDeeplink(id: id))
                openFromLogStore(.articles(.article(article)), state: &state)
                return .none

            case .logStore:
                return .none
                
            case let ._showToast(toast):
                guard toast.priority >= state.toastMessage?.priority ?? .low else { return .none }
                state.toastMessage = toast
                return .run { send in
                    try await Task.sleep(for: .seconds(toast.duration))
                    guard !Task.isCancelled else { return }
                    await send(.didFinishToastAnimation)
                }
                .cancellable(id: CancelID.showToast)
                .merge(with: .cancel(id: CancelID.showToast))
                
            case .didFinishToastAnimation:
                state.toastMessage = nil
                return .none
                
            case let .updateBadges(unread):
                let notifications = state.appSettings.notifications2
                
                var favoritesBadges = 0
                if notifications.contains(.favoritesImportant) {
                    favoritesBadges += unread.favoritesImportantCount
                } else if notifications.contains(.favorites) {
                    favoritesBadges += unread.favoritesCount
                }
                
                // Sometimes we have more favorites in general count than in an array, so we apply min() fix
                state.favoritesBadges = min(unread.favoritesUnreadCount, favoritesBadges)
                
                var profileBadges = 0
                profileBadges += notifications.contains(.qms) ? unread.qmsCount : 0
                profileBadges += notifications.contains(.qmsSystemEvents) ? unread.qmsSystemCount : 0
                
                let mentionsCount = min(unread.mentionsUnreadCount, (unread.siteMentionsCount + unread.forumMentionsCount))
                profileBadges += notifications.contains(.mentions) ? mentionsCount : 0

                state.profileBadges = profileBadges
                
                cacheClient.setUnread(unread)
                return .none
                
            case ._failedToConnect:
                return .run { _ in
                    // if let error = error as? PDAPIError {
                    //     switch error {
                    //     case .noInternet:
                    //         let toast = ToastMessage(
                    //             text: Localization.noInternetConnection,
                    //             isError: true,
                    //             duration: 999_999_999,
                    //             priority: .high
                    //         )
                    //         await toastClient.showToast(toast)
                    //     case .notDisconnected, .authStateNotSet, .invalidBootstrap:
                    //         analyticsClient.capture(error)
                    //     }
                    // } else {
                    //     await toastClient.showToast(.whoopsSomethingWentWrong)
                    //     analyticsClient.capture(error)
                    // }
                }
                
            case ._showErrorToast:
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }
                
            case .binding, .alert:
                return .none
                
            case let .didSelectTab(tab):
                if state.selectedTab == tab {
                    if #available(iOS 26, *) {
                        // System tabbar handles scrolls/pops by itself
                        return removeNotifications(&state)
                    } else {
                        return handleSameTabSelection(&state)
                    }
                } else {
                    return handleOtherTabSelection(newTab: tab, &state)
                }
                
            case .userDidLogin(userId: _):
                return .run { _ in
                    do {
                        let unread = try await apiClient.getUnread(type: .all)
                        await notificationsClient.showUnreadNotifications(unread)
                    } catch {
                        analyticsClient.capture(error)
                    }
                }
                
            case .userDidLogout:
                state.favoritesBadges = 0
                state.profileBadges = 0
                return .run { _ in
                    notificationsClient.setNotificationContext(context: nil)
                    await notificationsClient.removeNotifications(
                        categories: [.qmsMessage, .newTopic, .newPost, .forumMention, .siteMention]
                    )
                    await notificationsClient.showUnreadNotifications(.mockEmpty)
                }
                
                
                // MARK: - Deeplinks
                
                // TODO: Merge these two actions below somehow
                
            case let .deeplink(url):
                do {
                    let deeplink = try DeeplinkHandler().handleOuterToInnerURL(url)
                    return showScreenForDeeplink(deeplink, sourceURL: url, state: &state)
                } catch {
                    analyticsClient.capture(error)
                    state.alert = AlertState {
                        TextState("Unable to open link", bundle: .module)
                    }
                }
                return .none
                
            case let .appDelegate(.userNotification(identifier)):
                do {
                    let deeplink = try DeeplinkHandler().handleNotification(identifier)
                    return showScreenForDeeplink(deeplink, sourceURL: URL(string: identifier)!, state: &state)
                } catch {
                    analyticsClient.capture(error)
                    state.alert = AlertState {
                        TextState("Unable to open link", bundle: .module)
                    }
                }
                return .none
                
                // MARK: - ScenePhase
                
            case let .scenePhaseDidChange(from: _, to: newPhase):
                let isLoggedIn = state.userSession != nil
                return .run { send in
                    if newPhase == .active {
                        try? await apiClient.connect(inBackground: false)
                        notificationCenter.post(name: .sceneBecomeActive, object: nil)
                        
                        if isLoggedIn {
                            let unread = try await apiClient.getUnread(type: .all)
                            await notificationsClient.showUnreadNotifications(unread)
                        }
                    }
                    
                    if newPhase == .background {
                        if isLoggedIn {
                            await send(.registerBackgroundTask)
                        }
                        await apiClient.disconnect()
                    }
                }
                
            case .registerBackgroundTask:
                // return .send(.syncUnreadTaskInvoked) // For test purposes
                guard state.userSession != nil else { return .none }
                guard state.appSettings.notificationsDeliveryMethod == .background else { return .none }
                
                let request = BGAppRefreshTaskRequest(identifier: state.notificationsId)
                request.earliestBeginDate = .now.addingTimeInterval(15 * 60) // 15 minutes by default
                do {
                    try BGTaskScheduler.shared.submit(request)
                    logger.info("[AppRefresh] Successfully scheduled BGAppRefreshTaskRequest")
                    // Set breakpoint here and run:
                    // e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"com.subvert.forpda.background.notifications"]
                } catch {
                    analyticsClient.capture(error)
                }
                return .none
                
            case .backgroundTaskInvoked:
                guard state.userSession != nil else { return .none }
                
                switch state.appSettings.notificationsDeliveryMethod {
                case .push:
                    BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: state.notificationsId)
                    return .none
                case .background:
                    break
                }
                
                return .run { [appSettings = state.appSettings] send in
                    do {
                        
                        guard try await notificationsClient.hasPermission() else { return }
                        logger.info("[AppRefresh] Notifications permission is granted")
                        
                        guard appSettings.notifications2.isAnyEnabled else { return }
                        logger.info("[AppRefresh] Notifications enabled in settings")
                        
                        try await apiClient.connect(inBackground: true)
                        logger.info("[AppRefresh] Successfully connected. Fetching notifications...")
                        
                        let unread = try await apiClient.getUnread(type: .all)
                        logger.info("[AppRefresh] Successfully fetched. Preparing to show notifications..")
                        
                        await notificationsClient.showUnreadNotifications(unread)
                        logger.info("[AppRefresh] Successfully shown notifications")
                        
                    } catch {
                        analyticsClient.capture(error)
                    }
                }
                
            case let .articlesTab(.delegate(.showTabBar(show))),
                let .favoritesTab(.delegate(.showTabBar(show))),
                let .forumTab(.delegate(.showTabBar(show))),
                let .bookmarksTab(.delegate(.showTabBar(show))),
                let .moreTab(.delegate(.showTabBar(show))):
                state.showTabBar = show
                return .none
                
            case let .articlesTab(.delegate(.switchTab(to: tab))),
                let .favoritesTab(.delegate(.switchTab(to: tab))),
                let .forumTab(.delegate(.switchTab(to: tab))),
                let .bookmarksTab(.delegate(.switchTab(to: tab))),
                let .moreTab(.delegate(.switchTab(to: tab))):
                state.previousTab = state.selectedTab
                state.selectedTab = tab
                return .none
                
            case .articlesTab, .favoritesTab, .forumTab, .bookmarksTab, .moreTab:
                return .none
                
            case .appDelegate:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
        .ifLet(\.$logStore, action: \.logStore) {
            LogStoreFeature()
        }
    }
    
    // MARK: - Private Functions

    private func openFromLogStore(_ destination: Path.State, state: inout State) {
        state.logStore = nil
        switch state.selectedTab {
        case .articles:  state.articlesTab.path.append(destination)
        case .favorites: state.favoritesTab.path.append(destination)
        case .forum:     state.forumTab.path.append(destination)
        case .bookmarks: state.bookmarksTab.path.append(destination)
        case .more:      state.moreTab.path.append(destination)
        }
    }
    
    @available(iOS, deprecated: 26, message: "System tabbar handles scrolls/pops by itself")
    private func handleSameTabSelection(_ state: inout State) -> Effect<Action> {
        switch state.selectedTab {
        case .articles:
            if let firstID = state.articlesTab.path.ids.first {
                return .send(.articlesTab(.path(.popFrom(id: firstID))))
            }
            return .send(.articlesTab(.root(.articles(.articlesList(.scrollToTop)))))
            
        case .favorites:
            state.favoritesTab.path.removeAll()
            
        case .forum:
            state.forumTab.path.removeAll()
            
        case .bookmarks:
            state.bookmarksTab.path.removeAll()
            
        case .more:
            state.moreTab.path.removeAll()
        }
        
        return removeNotifications(&state)
    }
    
    private func handleOtherTabSelection(newTab: AppTab, _ state: inout State) -> Effect<Action> {
        state.previousTab = state.selectedTab
        state.selectedTab = newTab
        return removeNotifications(&state)
    }
    
    // TODO: does nothing, inspect it
    private func removeNotifications(_ state: inout State) -> Effect<Action> {
        return .run { [tab = state.selectedTab] _ in
            switch tab {
            case .articles, .forum, .bookmarks, .more:
                break
            case .favorites:
                break
                // await notificationsClient.removeNotifications(categories: [.forum, .topic])
            }
        }
    }
    
    private func refreshFavoritesTab(_ state: inout State) -> Effect<Action> {
        return .send(.favoritesTab(.root(.favorites(.internal(.refresh)))))
    }
    
    private func showScreenForDeeplink(_ deeplink: Deeplink, sourceURL: URL, state: inout State) -> Effect<Action> {
        let action = StackTab.Action.deeplink(deeplink, sourceURL: sourceURL)
        switch state.selectedTab {
        case .articles:  return .send(.articlesTab(action))
        case .favorites: return .send(.favoritesTab(action))
        case .forum:     return .send(.forumTab(action))
        case .bookmarks: return .send(.bookmarksTab(action))
        case .more:      return .send(.moreTab(action))
        }
    }
}

// MARK: - Extensions

extension UIApplication.State {
    var description: String {
        switch self {
        case .active:
            return "active"
        case .inactive:
            return "inactive"
        case .background:
            return "background"
        @unknown default:
            fatalError()
        }
    }
}

extension ScenePhase {
    var description: String {
        switch self {
        case .background: return "background"
        case .inactive: return "inactive"
        case .active: return "active"
        @unknown default: fatalError()
        }
    }
}

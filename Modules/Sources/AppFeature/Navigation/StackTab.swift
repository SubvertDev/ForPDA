//
//  StackTab.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 30.03.2025.
//

import Foundation

import AnalyticsClient
import BookmarksFeature
import DeeplinkHandler
import Models
import TCAExtensions
import NotificationsClient

import ComposableArchitecture
import ArticleFeature
import SettingsFeature
import NotificationsFeature
import DeveloperFeature
import ForumFeature
import TopicFeature
import FavoritesRootFeature
import FavoritesFeature
import ProfileFeature
import AnnouncementFeature
import HistoryFeature
import MentionsFeature
import QMSListFeature
import QMSFeature
import ReputationFeature
import AuthFeature
import SearchFeature
import SearchResultFeature
import DeviceSpecificationsFeature
import DeviceTypeFeature
import TicketsListFeature
import TicketFeature
import ForumEventLogFeature
import ReputationChangeFeature

@Reducer
public struct StackTab: Reducer, Sendable {
    
    // MARK: - Destinations
        
    @Reducer
    public enum Destination {
        case changeReputation(ReputationChangeFeature)
        
        @CasePathable
        public enum Action {
            case changeReputation(ReputationChangeFeature.Action)
        }
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Presents public var destination: Destination.State?
        
        public var root: Path.State
        public var path: StackState<Path.State>
        public var showTabBar: Bool
        
        public var notificationsContext: NotificationContext? {
            if path.isEmpty, case .favorites = root {
                return .favorites
            }
            
            switch path.last {
            case .more(.mentions):
                return .mentions
            case let .qms(.qms(state)):
                return .chat(id: state.chatId)
            case let .forum(.topic(state)):
                return .topic(id: state.topicId)
            default:
                return nil
            }
        }
        
        public init(
            root: Path.State,
            path: StackState<Path.State> = .init(),
            showTabBar: Bool = true
        ) {
            self.root = root
            self.path = path
            self.showTabBar = showTabBar
        }
    }
    
    // MARK: - Action
    
    public enum Action {
        case destination(PresentationAction<Destination.Action>)
        
        case onAppear
        case root(Path.Action)
        case path(StackActionOf<Path>)
        case deeplink(Deeplink, sourceURL: URL)
        
        case delegate(Delegate)
        public enum Delegate {
            case showTabBar(Bool)
            case switchTab(to: AppTab)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.analyticsClient) private var analytics
    @Dependency(\.notificationCenter) private var notificationCenter
    @Dependency(\.notificationsClient) private var notificationsClient
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        Scope(\.root, action: \.root) {
            Path.body
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case .onAppear:
                notificationsClient.setNotificationContext(context: state.notificationsContext)
                return .none
                
            case let .root(pathAction), let .path(.element(id: _, action: pathAction)):
                return handleNavigation(action: pathAction, state: &state)
                
            case let .deeplink(deeplink, url):
                return navigate(to: deeplink, sourceURL: url, state: &state)
                
            case .path, .delegate, .destination:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
        .ifLet(\.$destination, action: \.destination)
        .onChange(of: \.path) { _, state in
            notificationsClient.setNotificationContext(context: state.notificationsContext)
            
            let hasArticle = state.path.contains(where: { $0.is(\.articles.article) })
            let hasQms = state.path.contains(where: { $0.is(\.qms) })
            let hasSearch = state.path.last(is: \.search.search) != nil
            let showTabBar = !hasArticle && !hasQms && !hasSearch
            if state.showTabBar != showTabBar {
                state.showTabBar = showTabBar
                return .send(.delegate(.showTabBar(state.showTabBar)))
            }
            return .none
        }
    }
    
    // MARK: - Navigation
    
    private func handleNavigation(action: Path.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .articles(action):
            return handleArticlesPathNavigation(action: action, state: &state)
            
        case let .devDB(action):
            return handleDevDBPathNavigation(action: action, state: &state)
            
        case let .favorites(action):
            return handleFavoritesPathNavigation(action: action, state: &state)
            
        case let .forum(action):
            return handleForumPathNavigation(action: action, state: &state)
            
        case let .tickets(action):
            return handleTicketsPathNavigation(action: action, state: &state)
            
        case let .more(action):
            return handleMorePathNavigation(action: action, state: &state)
            
        case let .settings(action):
            return handleSettingsPathNavigation(action: action, state: &state)
            
        case let .search(action):
            return handleSearchPathNavigation(action: action, state: &state)
            
        case let .qms(action):
            return handleQMSPathNavigation(action: action, state: &state)
            
        case let .auth(action):
            return handleAuthNavigation(action: action, state: &state)
        }
    }
    
    // MARK: - Articles
    
    private func handleArticlesPathNavigation(action: Path.Articles.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .articlesList(.delegate(.openArticle(preview))):
            state.path.append(.articles(.article(ArticleFeature.State(articlePreview: preview))))
            
        case let .articlesList(.delegate(.openSearch(on))):
            state.path.append(.search(.search(SearchFeature.State(on: on))))
            
        case let .article(.delegate(.handleDeeplink(id))):
            let preview = ArticlePreview.innerDeeplink(id: id)
            state.path.append(.articles(.article(ArticleFeature.State(articlePreview: preview))))
            
        case let .article(.comments(.element(id: _, action: .profileTapped(id)))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - DevDB
    
    private func handleDevDBPathNavigation(action: Path.DevDB.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .type(.delegate(.openDevice(tag))):
            state.path.append(.devDB(.specifications(DeviceSpecificationsFeature.State(tag: tag, subTag: nil))))
            
        case let .type(.delegate(.openVendorsList(type))):
            state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .vendorsList(type)))))
            
        case let .type(.delegate(.openVendor(code, type))):
            state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .vendor(code, type: type)))))
            
        case let .specifications(.delegate(.openDevice(tag, subTag))):
            state.path.append(.devDB(.specifications(DeviceSpecificationsFeature.State(tag: tag, subTag: subTag))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Favorites
    
    private func handleFavoritesPathNavigation(action: FavoritesFeature.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .delegate(.openForum(id: id, name: name)):
            state.path.append(.forum(.forum(ForumFeature.State(forumId: id, forumName: name))))
            
        case let .delegate(.openTopic(id: id, name: name, goTo: goTo)):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, topicName: name, goTo: goTo))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Forum
    
    private func handleForumPathNavigation(action: Path.Forum.Action, state: inout State) -> Effect<Action> {
        switch action {
            
            // Forum List
            
        case let .forumList(.delegate(.openForum(id: id, name: name))):
            state.path.append(.forum(.forum(ForumFeature.State(forumId: id, forumName: name))))
            
        case let .forumList(.delegate(.openSearch(on))):
            state.path.append(.search(.search(SearchFeature.State(on: on))))
            
        case let .forumList(.delegate(.handleForumRedirect(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
            // Forum
            
        case let .forum(.delegate(.openAnnouncement(id: id, name: name))):
            state.path.append(.forum(.announcement(AnnouncementFeature.State(id: id, name: name))))
            
        case let .forum(.delegate(.openForum(id: id, name: name))):
            state.path.append(.forum(.forum(ForumFeature.State(forumId: id, forumName: name))))
            
        case let .forum(.delegate(.openTopic(id: id, name: name, goTo: goTo))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, topicName: name, goTo: goTo))))
            
        case let .forum(.delegate(.openTickets(forumId))):
            state.path.append(.tickets(.ticketsList(TicketsListFeature.State(type: .forum(forumId)))))
            
        case let .forum(.delegate(.openSearch(on, navigation))):
            state.path.append(.search(.search(SearchFeature.State(on: on, navigation: navigation))))
            
        case let .forum(.delegate(.openUser(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .forum(.delegate(.handleRedirect(url))):
            return handleInnerDeeplink(url: url, state: &state)
                        
            // Topic
            
        case let .topic(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .topic(.delegate(.openUser(id: id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .topic(.delegate(.openTickets(id))):
            state.path.append(.tickets(.ticketsList(TicketsListFeature.State(type: .topic(id)))))
            
        case let .topic(.delegate(.openTopic(id: id))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, goTo: .last))))
            
        case let .topic(.delegate(.openEventLog(id, type))):
            state.path.append(.forum(.eventLog(ForumEventLogFeature.State(id: id, type: type))))
            
        case let .topic(.delegate(.openSearch(on, navigation))):
            state.path.append(.search(.search(SearchFeature.State(on: on, navigation: navigation))))
            
        case let .topic(.delegate(.openSearchResult(options))):
            state.path.append(.search(.searchResult(SearchResultFeature.State(search: options))))
            
        case .topic(.delegate(.openedLastPage)):
            for (id, element) in zip(state.path.ids, state.path).reversed() where element.is(\.forum.forum) {
                return .send(.path(.element(id: id, action: .forum(.forum(.internal(.refresh))))))
            }
            
            // Event Log
            
        case let .eventLog(.delegate(.openUser(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .eventLog(.delegate(.openTopic(id))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, goTo: .first))))
            
        case let .eventLog(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
            // Announcement
            
        case let .announcement(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Tickets
    
    private func handleTicketsPathNavigation(action: Path.Tickets.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .ticketsList(.delegate(.openTicket(id))):
            state.path.append(.tickets(.ticket(TicketFeature.State(id: id))))
            
        case let .ticketsList(.delegate(.openUser(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .ticket(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .ticket(.delegate(.openUser(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Profile
    
    private func handleMorePathNavigation(action: Path.More.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .more(.delegate(.openProfile(userId, user))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: userId, user: user))))
            
        case .more(.delegate(.openQms)):
            state.path.append(.qms(.qmsList(QMSListFeature.State())))
            
        case .more(.delegate(.openMentions)):
            state.path.append(.more(.mentions(MentionsFeature.State())))
            
        case .more(.delegate(.openHistory)):
            state.path.append(.more(.history(HistoryFeature.State())))
            
        case .more(.delegate(.openDevDB)):
            state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .index))))
            
        case .more(.delegate(.openTickets)):
            state.path.append(.tickets(.ticketsList(TicketsListFeature.State(type: .list))))
            
        case .more(.delegate(.openSettings)):
            state.path.append(.settings(.settings(SettingsFeature.State())))
            
        case let .more(.delegate(.openDeeplink(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .profile(.delegate(.openChat(userId))):
            state.path.append(.qms(.qmsList(QMSListFeature.State(goTo: userId))))
            
        case let .profile(.delegate(.openSearch(options))):
            state.path.append(.search(.searchResult(SearchResultFeature.State(search: options))))
            
        case let .profile(.delegate(.openReputation(id))):
            state.path.append(.more(.reputation(ReputationFeature.State(userId: id))))
                        
        case let .profile(.delegate(.openDevice(tag))):
            state.path.append(.devDB(.specifications(DeviceSpecificationsFeature.State(tag: tag, subTag: ""))))
        case let .profile(.delegate(.openTopic(id))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id))))
            
        case let .profile(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .history(.delegate(.openTopic(id: id, name: name, goTo: goTo))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, topicName: name, goTo: goTo))))
            
        case let .bookmarks(.delegate(.openFolder(id: id, name: name))):
            state.path.append(.more(.bookmarks(BookmarksFeature.State(folderId: id, folderName: name))))
            
        case let .bookmarks(.delegate(.openURL(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .mentions(.delegate(.openArticle(sourceId: sourceId, targetId: targetId))):
            let articlePreview = ArticlePreview.innerDeeplink(id: sourceId)
            state.path.append(.articles(.article(ArticleFeature.State.init(articlePreview: articlePreview, scrollToId: targetId))))
            
        case let .mentions(.delegate(.openTopic(id: id, name: name, goTo: goTo))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, topicName: name, goTo: goTo))))
            
        case let .reputation(.delegate(.openProfile(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .reputation(.delegate(.openTopic(topicId: topicId, name: name, goTo: goTo))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: topicId, topicName: name, goTo: goTo))))
            
        case let .reputation(.delegate(.openArticle(articleId: articleId))):
            let preview = ArticlePreview.innerDeeplink(id: articleId)
            state.path.append(.articles(.article(ArticleFeature.State(articlePreview: preview))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Settings
    
    private func handleSettingsPathNavigation(action: Path.Settings.Action, state: inout State) -> Effect<Action> {
        switch action {
        case .settings(.delegate(.openNavigationSettings)):
            state.path.append(.settings(.navigation(NavigationSettingsFeature.State())))
            
        case .settings(.delegate(.openNotificationsSettings)):
            state.path.append(.settings(.notifications(NotificationsFeature.State())))
            
        case .settings(.delegate(.openDeveloperMenu)):
            state.path.append(.settings(.developer(DeveloperFeature.State())))
            
        case let .settings(.delegate(.openDeeplink(url))):
            return handleInnerDeeplink(url: url, state: &state)

        default:
            break
        }
        return .none
    }
    
    // MARK: - Search
    
    private func handleSearchPathNavigation(action: Path.Search.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .search(.delegate(.searchOptionsConstructed(options))):
            state.path.append(.search(.searchResult(SearchResultFeature.State(search: options))))
            
        case let .search(.delegate(.userProfileTapped(userId))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: userId))))
            
        case let .searchResult(.delegate(.openTopic(id, goTo))):
            state.path.append(.forum(.topic(TopicFeature.State(topicId: id, goTo: goTo))))
            
        case let .searchResult(.delegate(.openArticle(preview))):
            state.path.append(.articles(.article(ArticleFeature.State(articlePreview: preview))))
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - QMS
    
    private func handleQMSPathNavigation(action: Path.QMS.Action, state: inout State) -> Effect<Action> {
        switch action {
        case let .qmsList(.delegate(.openQMSChat(id))):
            state.path.append(.qms(.qms(QMSFeature.State(chatId: id))))
            
        case let .qmsList(.delegate(.openProfile(id))):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .qms(.delegate(.handleUrl(url))):
            return handleInnerDeeplink(url: url, state: &state)
            
        case let .qms(.delegate(.fullyRead(userId))):
            for (id, element) in zip(state.path.ids, state.path).reversed() where element.is(\.qms.qmsList) {
                return .send(.path(.element(id: id, action: .qms(.qmsList(.internal(.loadUser(userId)))))))
            }
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Auth
    
    private func handleAuthNavigation(action: AuthFeature.Action, state: inout State) -> Effect<Action> {
        // Also make necessary changes to delegate actions in AppFeature
        switch action {
        case .delegate(.loginSuccess(_)):
            fatalError("Auth navigation must be handled in ProfileFlow enum reducer")
            
        default:
            break
        }
        return .none
    }
    
    // MARK: - Deeplinks
    
    enum DeeplinkHandlingError: Error {
        case failedToParseSamePagePost
        case unknownGoToType(GoTo)
        case unknownTopicCase(URL)
    }
    
    private func handleInnerDeeplink(url: URL, state: inout State) -> Effect<Action> {
        do {
            let deeplink = try DeeplinkHandler().handleInnerToInnerURL(url)
            return navigate(to: deeplink, sourceURL: url, state: &state)
        } catch {
            if case let .externalURL(externalURL) = error {
                return .run { _ in await open(url: externalURL) }
            } else if case let .fileDownload(url: url) = error {
                return .run { [url] _ in
                    let resultUrl = await DeeplinkHandler().handleInnerToOuterURL(url)
                    await open(url: resultUrl)
                }
            } else {
                analytics.capture(error)
            }
            
            if let encodedUrl = url.absoluteString.removingPercentEncoding,
               let url = URL(string: encodedUrl) {
                return .run { _ in await open(url: url) }
            } else {
                analytics.capture(error)
                return .none
            }
        }
    }
    
    private func navigate(to deeplink: Deeplink, sourceURL: URL, state: inout State) -> Effect<Action> {
        switch deeplink {
        case let .topic(id: targetId, goTo: goTo, filter: filter):
            if let targetId {
                // Deeplink in the same OR other topic
                if let (id, element) = state.path.last(is: \.forum.topic), let topicId = element.forum?.topic?.topicId, topicId == targetId {
                    if case let .post(goToId) = goTo {
                        guard let hasPostOnTheSamePage = element.forum?.topic?.topic?.posts.map({ $0.id }).contains(goToId) else {
                            analytics.capture(DeeplinkHandlingError.failedToParseSamePagePost)
                            return .none
                        }
                        if hasPostOnTheSamePage {
                            // Post is on the same page, scrolling to
                            // TODO: send goTo via action or state?
                            state.path[id: id, case: \.forum.topic]?.goTo = goTo
                            return .send(.path(.element(id: id, action: .forum(.topic(.internal(.load))))))
                        } else {
                            // Post is NOT on the same page, opening new screen
                            state.path.append(.forum(.topic(TopicFeature.State(topicId: targetId, goTo: goTo, postsFilter: filter))))
                            return .none
                        }
                    } else {
                        analytics.capture(DeeplinkHandlingError.unknownGoToType(goTo))
                        return .none
                    }
                }
                
                // Different topic id or non-topic screen, pushing new screen instead
                state.path.append(.forum(.topic(TopicFeature.State(topicId: targetId, goTo: goTo, postsFilter: filter))))
            } else if let (id, _) = state.path.last(is: \.forum.topic) {
                // Deeplink in the same topic ONLY (inner-inner deeplink case)
                state.path[id: id, case: \.forum.topic]?.goTo = goTo
                return .send(.path(.element(id: id, action: .forum(.topic(.internal(.load))))))
            } else {
                // Deeplink from non-topic screen (e.g. QMS) with no targetId
                analytics.capture(DeeplinkHandlingError.unknownTopicCase(sourceURL))
                return .run { [sourceURL] _ in await open(url: sourceURL) }
            }
            
        case let .forum(id: id, page: page):
            state.path.append(.forum(.forum(ForumFeature.State(forumId: id, initialPage: page))))
            
        case let .eventLog(id, type):
            state.path.append(.forum(.eventLog(ForumEventLogFeature.State(id: id, type: type))))
            
        case let .announcement(id: id):
            state.path.append(.forum(.announcement(AnnouncementFeature.State(id: id))))
            
        case let .user(id: id):
            state.path.append(.more(.profile(ProfileFeature.State(userId: id))))
            
        case let .qms(id: id):
            state.path.append(.qms(.qms(QMSFeature.State(chatId: id))))
            
        case let .ticketsList(offset: offset):
            state.path.append(.tickets(.ticketsList(TicketsListFeature.State(type: .list, initialOffset: offset))))
            
        case let .ticket(id: id):
            state.path.append(.tickets(.ticket(TicketFeature.State(id: id))))
            
        case let .search(options: options):
            state.path.append(.search(.searchResult(SearchResultFeature.State(search: options))))
            
        case let .device(goTo):
            switch goTo {
            case .index:
                state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .index))))
            case .vendorsList(let type):
                state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .vendorsList(type)))))
            case .vendor(let vendorName, let type):
                state.path.append(.devDB(.type(DeviceTypeFeature.State(content: .vendor(vendorName, type: type)))))
            case .device(let tag, let subTag):
                state.path.append(.devDB(.specifications(DeviceSpecificationsFeature.State(tag: tag, subTag: subTag))))
            }
            
        case let .article(id: id, title: title, imageUrl: imageUrl, scrollToId):
            // TODO: inner vs outer?
            let preview = ArticlePreview.outerDeeplink(id: id, imageUrl: imageUrl, title: title)
            state.path.append(.articles(.article(ArticleFeature.State(articlePreview: preview, scrollToId: scrollToId))))
            
        case let .changeReputation(userId, action, content, message):
            let feature = ReputationChangeFeature.State(
                userId: userId,
                action: action,
                content: content,
                message: message
            )
            state.destination = .changeReputation(feature)
        }
        
        return .none
    }
}

extension StackTab.Destination.State: Equatable {}

extension StackState<Path.State> {
    func last(is keyPath: PartialCaseKeyPath<Path.State>) -> (StackElementID, Path.State)? {
        guard let (id, element) = Array(zip(ids, self)).last else { return nil }
        guard element.is(keyPath) else { return nil }
        return (id, element)
    }
}

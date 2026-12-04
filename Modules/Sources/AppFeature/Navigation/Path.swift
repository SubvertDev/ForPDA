//
//  Path.swift
//  AppFeature
//
//  Created by Ilia Lubianoi on 30.03.2025.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import AnnouncementFeature
import ArticleFeature
import ArticlesListFeature
import BookmarksFeature
import DeveloperFeature
import DeviceSpecificationsFeature
import DeviceTypeFeature
import FavoritesRootFeature
import FavoritesFeature
import ForumEventLogFeature
import ForumFeature
import ForumsListFeature
import HistoryFeature
import MentionsFeature
import NotificationsFeature
import ProfileFeature
import QMSFeature
import QMSListFeature
import ReputationFeature
import SearchFeature
import SearchResultFeature
import SettingsFeature
import TicketFeature
import TicketsListFeature
import TopicFeature
import AuthFeature
import MoreFeature

@Reducer
public enum Path {
    case articles(Articles.Body = Articles.body)
    case devDB(DevDB.Body = DevDB.body)
    case favorites(FavoritesFeature)
    case forum(Forum.Body = Forum.body)
    case tickets(Tickets.Body = Tickets.body)
    case more(More.Body = More.body)
    case settings(Settings.Body = Settings.body)
    case search(Search.Body = Search.body)
    case qms(QMS.Body = QMS.body)
    case auth(AuthFeature)
    
    @Reducer
    public enum Articles {
        case articlesList(ArticlesListFeature)
        case article(ArticleFeature)
    }
    
    @Reducer
    public enum DevDB {
        case type(DeviceTypeFeature)
        case specifications(DeviceSpecificationsFeature)
    }
    
    @Reducer
    public enum More {
        case more(MoreFeature)
        case profile(ProfileFeature)
        case history(HistoryFeature)
        case bookmarks(BookmarksFeature)
        case mentions(MentionsFeature)
        case reputation(ReputationFeature)
    }
    
    @Reducer
    public enum Forum {
        case forumList(ForumsListFeature)
        case forum(ForumFeature)
        case announcement(AnnouncementFeature)
        case topic(TopicFeature)
        case eventLog(ForumEventLogFeature)
    }
    
    @Reducer
    public enum Tickets {
        case ticketsList(TicketsListFeature)
        case ticket(TicketFeature)
    }
    
    @Reducer
    public enum Settings {
        case settings(SettingsFeature)
        case navigation(NavigationSettingsFeature)
        case notifications(NotificationsFeature)
        case developer(DeveloperFeature)
    }
    
    @Reducer
    public enum Search {
        case search(SearchFeature)
        case searchResult(SearchResultFeature)
    }
    
    @Reducer
    public enum QMS {
        case qmsList(QMSListFeature)
        case qms(QMSFeature)
    }
}

extension Path.State: Equatable {}
extension Path.Articles.State: Equatable {}
extension Path.DevDB.State: Equatable {}
extension Path.More.State: Equatable {}
extension Path.Forum.State: Equatable {}
extension Path.Tickets.State: Equatable {}
extension Path.Settings.State: Equatable {}
extension Path.Search.State: Equatable {}
extension Path.QMS.State: Equatable {}

extension Path {
    @MainActor @ViewBuilder
    public static func view(_ store: Store<Path.State, Path.Action>) -> some View {
        switch store.case {
        case let .articles(path):
            ArticlesViews(path)
            
        case let .devDB(path):
            DevDBViews(path)
            
        case let .favorites(store):
            FavoritesScreen(store: store)
                .tracking(for: FavoritesScreen.self)
            
        case let .more(path):
            MoreViews(path)
            
        case let .forum(path):
            ForumViews(path)
            
        case let .tickets(path):
            TicketsViews(path)
            
        case let .settings(path):
            SettingsViews(path)
            
        case let .search(path):
            SearchViews(path)
            
        case let .qms(path):
            QMSViews(path)
            
        case let .auth(store):
            AuthScreen(store: store)
                .tracking(for: AuthScreen.self)
        }
    }
    
    @MainActor @ViewBuilder
    private static func ArticlesViews(_ store: Store<Path.Articles.State, Path.Articles.Action>) -> some View {
        switch store.case {
        case let .articlesList(store):
            ArticlesListScreen(store: store)
                .tracking(for: ArticlesListScreen.self)
            
        case let .article(store):
            ArticleScreen(store: store)
                .tracking(for: ArticleScreen.self, ["id": store.articlePreview.id])
        }
    }
    
    @MainActor @ViewBuilder
    private static func DevDBViews(_ store: Store<Path.DevDB.State, Path.DevDB.Action>) -> some View {
        switch store.case {
        case let .type(store):
            DeviceTypeScreen(store: store)
                .tracking(for: DeviceTypeScreen.self)

        case let .specifications(store):
            DeviceSpecificationsScreen(store: store)
                .tracking(for: DeviceSpecificationsScreen.self)
        }
    }
    
    @MainActor @ViewBuilder
    private static func MoreViews(_ store: Store<Path.More.State, Path.More.Action>) -> some View {
        switch store.case {
        case let .more(store):
            MoreScreen(store: store)
                .tracking(for: MoreScreen.self)
            
        case let .profile(store):
            ProfileScreen(store: store)
                .tracking(for: ProfileScreen.self, ["id": store.userId ?? 0])
            
        case let .history(store):
            HistoryScreen(store: store)
                .tracking(for: HistoryScreen.self)
            
        case let .bookmarks(store):
            BookmarksScreen(store: store)
                .tracking(for: BookmarksScreen.self)
            
        case let .mentions(store):
            MentionsScreen(store: store)
                .tracking(for: MentionsScreen.self)
            
        case let .reputation(store):
            ReputationScreen(store: store)
                .tracking(for: ReputationScreen.self)
        }
    }
    
    @MainActor @ViewBuilder
    private static func ForumViews(_ store: Store<Path.Forum.State, Path.Forum.Action>) -> some View {
        switch store.case {
        case let .forumList(store):
            ForumsListScreen(store: store)
                .tracking(for: ForumsListScreen.self)
            
        case let .forum(store):
            ForumScreen(store: store)
                .tracking(for: ForumScreen.self, ["id": store.forumId])
            
        case let .topic(store):
            TopicScreen(store: store)
                .tracking(for: TopicScreen.self, ["id": store.topicId])
            
        case let .eventLog(store):
            ForumEventLogScreen(store: store)
                .tracking(for: ForumEventLogScreen.self)
            
        case let .announcement(store):
            AnnouncementScreen(store: store)
                .tracking(for: AnnouncementScreen.self, ["id": store.announcementId])
        }
    }
    
    @MainActor @ViewBuilder
    private static func TicketsViews(_ store: Store<Path.Tickets.State, Path.Tickets.Action>) -> some View {
        switch store.case {
        case let .ticketsList(store):
            TicketsListScreen(store: store)
                .tracking(for: TicketsListScreen.self)
            
        case let .ticket(store):
            TicketScreen(store: store)
                .tracking(for: TicketScreen.self)
        }
    }
    
    @MainActor @ViewBuilder
    private static func SettingsViews(_ store: Store<Path.Settings.State, Path.Settings.Action>) -> some View {
        switch store.case {
        case let .settings(store):
            SettingsScreen(store: store)
                .tracking(for: SettingsScreen.self)
            
        case let .navigation(store):
            NavigationSettingsScreen(store: store)
                .tracking(for: NavigationSettingsScreen.self, fullDisplay: .onAppear)
            
        case let .notifications(store):
            NotificationsScreen(store: store)
                .tracking(for: NotificationsScreen.self, fullDisplay: .onAppear)
            
        case let .developer(store):
            DeveloperScreen(store: store)
                .tracking(for: DeveloperScreen.self, fullDisplay: .onAppear)
        }
    }
    
    @MainActor @ViewBuilder
    private static func SearchViews(_ store: Store<Path.Search.State, Path.Search.Action>) -> some View {
        switch store.case {
        case let .search(store):
            SearchScreen(store: store)
                .tracking(for: SearchScreen.self, fullDisplay: .onAppear)
            
        case let .searchResult(store):
            SearchResultScreen(store: store)
                .tracking(for: SearchResultScreen.self)
        }
    }
    
    @MainActor @ViewBuilder
    private static func QMSViews(_ store: Store<Path.QMS.State, Path.QMS.Action>) -> some View {
        switch store.case {
        case let .qmsList(store):
            QMSListScreen(store: store)
                .tracking(for: QMSListScreen.self)
            
        case let .qms(store):
            QMSScreen(store: store)
                .tracking(for: QMSScreen.self)
        }
    }
}

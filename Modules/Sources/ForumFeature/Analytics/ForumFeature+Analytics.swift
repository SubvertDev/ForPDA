//
//  ForumFeature+Analytics.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 20.03.2025.
//

import ComposableArchitecture
import AnalyticsClient

extension ForumFeature {
    
    struct Analytics: Reducer {
        typealias State = ForumFeature.State
        typealias Action = ForumFeature.Action
        
        @Dependency(\.analyticsClient) var analytics

        var body: some Reducer<State, Action> {
            Reduce<State, Action> { state, action in
                switch action {
                case .destination:
                    break
                    
                case .pageNavigation(.offsetChanged(to: _)):
                    analytics.addBreadcrumb(
                        category: "ForumPageNavigation",
                        message: nil,
                        data: [
                            "id": state.forumId,
                            "page": state.pageNavigation.page
                        ],
                        type: "ui"
                    )
                    
                case .pageNavigation:
                    break
                    
                case .view(.onFirstAppear), .view(.onNextAppear), .view(.searchButtonTapped):
                    break
                    
                case .view(.onRefresh):
                    analytics.log(ForumEvent.onRefresh)
                    
                case let .view(.topicTapped(topic, showUnread)):
                    analytics.log(ForumEvent.topicTapped(topic.id, showUnread))
                    
                case let .view(.subforumRedirectTapped(url)):
                    analytics.log(ForumEvent.subforumRedirectTapped(url))
                    
                case let .view(.globalAnnouncementUrlTapped(url)):
                    analytics.log(ForumEvent.globalAnnouncementUrlTapped(url))
                    
                case let .view(.subforumTapped(forum)):
                    analytics.log(ForumEvent.subforumTapped(forum.id, forum.name))
                    
                case let .view(.announcementTapped(id: id, name: name)):
                    analytics.log(ForumEvent.announcementTapped(id, name))
                    
                case let .view(.sectionExpandTapped(kind)):
                    analytics.log(ForumEvent.sectionExpandTapped(kind.rawValue))
                    
                case let .view(.contextOptionMenu(option)):
                    switch option {
                    case .sort:
                        break // TODO: Add
                    case .toBookmarks:
                        analytics.log(ForumEvent.menuAddToBookmarks(state.forumId))
                    case .createTopic:
                        break // TODO: Add
                    case .tickets:
                        // MARK: Moderator tools are skip analytics
                        break
                    }
                    
                case .view(.contextTopicToolsMenu),
                     .view(.topicSelectionTapped),
                     .view(.disableMultiSelectionModeButtonTapped):
                    // MARK: Moderator tools are skip analytics
                    break
                    
                case let .view(.contextTopicMenu(option, topic)):
                    switch option {
                    case .open:
                        analytics.log(ForumEvent.menuOpen(topic.id))
                    case .goToEnd:
                        analytics.log(ForumEvent.menuGoToEnd(topic.id))
                    case .edit:
                        analytics.log(ForumEvent.menuEdit(topic.id))
                    case .select:
                        // MARK: Moderator tools are skip analytics
                        break
                    }
                    
                case let .view(.contextCommonMenu(option, id, isForum)):
                    switch option {
                    case .stat:
                        analytics.log(ForumEvent.menuStat(id, isForum))
                    case .markRead:
                        analytics.log(ForumEvent.menuMarkRead(id, isForum))
                    case .copyLink:
                        analytics.log(ForumEvent.menuCopyLink(id, isForum))
                    case .openInBrowser:
                        analytics.log(ForumEvent.menuOpenInBrowser(id, isForum))
                    case let .setFavorite(state):
                        analytics.log(ForumEvent.menuSetFavorite(id, isForum, state))
                    }
                    
                case .internal(.refresh):
                    break
                    
                case let .internal(.loadForum(offset: offset)):
                    analytics.log(ForumEvent.loadingStart(offset))
                    
                case let .internal(.forumResponse(response)):
                    switch response {
                    case .success:
                        analytics.log(ForumEvent.loadingSuccess)
                    case let .failure(error):
                        analytics.log(ForumEvent.loadingFailure(error))
                    }
                    
                case .delegate:
                    break
                }
                
                return .none
            }
        }
    }
}

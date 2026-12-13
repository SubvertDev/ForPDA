//
//  ParsingClient.swift
//  ForPDA
//
//  Created by Subvert on 14.12.2022.
//

import Foundation
import ComposableArchitecture
import Models

// MARK: - Client

@DependencyClient
public struct ParsingClient: Sendable {
    // Articles
    public var parseArticlesList: @Sendable (_ response: String) async throws -> [ArticlePreview]
    public var parseArticle: @Sendable (_ response: String) async throws -> Article
    public var parseArticleElements: @Sendable (_ article: Article) async throws -> [ArticleElement]
    
    // Auth
    public var parseCaptchaUrl: @Sendable (_ response: String) async throws -> URL
    public var parseLogin: @Sendable (_ response: String) async throws -> AuthResponse
    
    // User
    public var parseUser: @Sendable (_ response: String) async throws -> User
    public var parseReputationVotes: @Sendable ( _ response: String) async throws -> ReputationVotes
    public var parseAvatarUrl: @Sendable (_ response: String) async throws -> UserAvatarResponseType
    
    // User Punishment
    public var parseUserPunishmentTemplates: @Sendable (_ response: String) async throws -> [UserPunishmentCategory]
    
    // Bookmarks
    public var parseBookmarksList: @Sendable (_ response: String) async throws -> [Bookmark]
    
    // Forum
    public var parseForumsList: @Sendable (_ response: String) async throws -> [ForumInfo]
    public var parseForumJump: @Sendable (_ response: String) async throws -> ForumJump
    public var parseForum: @Sendable (_ response: String) async throws -> Forum
    public var parseForumStat: @Sendable (_ response: String) async throws -> ForumStat
    public var parseForumEventLog: @Sendable (_ response: String) async throws -> [ForumEventLog]
    public var parseTopic: @Sendable (_ response: String) async throws -> Topic
    public var parseTopicViewers: @Sendable (_ response: String) async throws -> TopicViewers
    public var parseAnnouncement: @Sendable (_ response: String) async throws -> Announcement
    public var parseFavorites: @Sendable (_ response: String) async throws -> Favorite
    public var parseHistory: @Sendable (_ response: String) async throws -> History
    public var parseMentions: @Sendable (_ response: String) async throws -> Mentions
    public var parsePostPreview: @Sendable (_ response: String) async throws -> PreviewSendResponse
    public var parsePostSendResponse: @Sendable (_ response: String) async throws -> PostSendResponse
    public var parsePostKarmaHistory: @Sendable (_ response: String) async throws -> [PostKarmaVote]
    public var parseTemplatePreview: @Sendable (_ response: String) async throws -> PreviewSendResponse
    public var parseTemplateSend: @Sendable (_ response: String) async throws -> TemplateSend
    
    // Search
    public var parseSearch: @Sendable (_ response: String) async throws -> SearchResponse
    public var parseSearchUsers: @Sendable (_ response: String) async throws -> SearchUsersResponse
    
    // Write Form
    public var parseWriteForm: @Sendable (_ response: String) async throws -> [FormFieldType]
    
    // Extra
    public var parseUnread: @Sendable (_ response: String) async throws -> Unread
    
    // QMS
    public var parseQmsList: @Sendable (_ response: String) async throws -> QMSList
    public var parseQmsUser: @Sendable (_ response: String) async throws -> QMSUser
    public var parseQmsChat: @Sendable (_ response: String) async throws -> QMSChat
    
    // DevDB
    public var parseDeviceBrands: @Sendable (_ response: String) async throws -> DeviceVendorsList
    public var parseDeviceVendor: @Sendable (_ response: String) async throws -> DeviceVendor
    public var parseDeviceSpecifications: @Sendable (_ response: String) async throws -> DeviceSpecifications
    
    // Ticket
    public var parseTicketsList: @Sendable (_ response: String) async throws -> TicketsList
    public var parseTicket: @Sendable (_ response: String) async throws -> Ticket
    public var parseChangeTicketStatus: @Sendable (_ response: String) async throws -> TicketStatusChangeResponse
    public var parseTicketStatusHistory: @Sendable (_ response: String) async throws -> [TicketStatusHistory]
}

// MARK: - Dependency Key

extension ParsingClient: DependencyKey {
    
    // MARK: - Live Value
    
    public static let liveValue = Self(
        parseArticlesList: { response in
            return try ArticlesListParser.parse(from: response)
        },
        parseArticle: { response in
            return try ArticleParser.parse(from: response)
        },
        parseArticleElements: { article in
            return try ArticleElementParser.parse(from: article)
        },
        parseCaptchaUrl: { response in
            return try AuthParser.parseCaptchaUrl(from: response)
        },
        parseLogin: { response in
            return try AuthParser.parseLoginResponse(from: response)
        },
        parseUser: { response in
            return try ProfileParser.parseUser(from: response)
        },
        parseReputationVotes: { response in
            return try ReputationParser.parse(from: response)
        },
        parseAvatarUrl: { response in
            return try ProfileParser.parseAvatarUrl(from: response)
        },
        parseUserPunishmentTemplates: { response in
            return try UserPunishmentParser.parseTemplateCategories(from: response)
        },
        parseBookmarksList: { response in
            return try BookmarksParser.parse(from: response)
        },
        parseForumsList: { response in
            return try ForumParser.parseForumList(from: response)
        },
        parseForumJump: { response in
            return try ForumParser.parseForumJump(from: response)
        },
        parseForum: { response in
            return try ForumParser.parse(from: response)
        },
        parseForumStat: { response in
            return try ForumParser.parseForumStat(from: response)
        },
        parseForumEventLog: { response in
            return try ForumParser.parseForumEventLog(from: response)
        },
        parseTopic: { response in
            return try TopicParser.parse(from: response)
        },
        parseTopicViewers: { response in
            return try TopicParser.parseTopicViewers(from: response)
        },
        parseAnnouncement: { response in
            return try ForumParser.parseAnnouncement(from: response)
        },
        parseFavorites: { response in
            return try FavoriteParser.parse(from: response)
        },
        parseHistory: { response in
            return try HistoryParser.parse(from: response)
        },
        parseMentions: { response in
            return try MentionsParser.parse(from: response)
        },
        parsePostPreview: { response in
            return try TopicParser.parsePostPreview(from: response)
        },
        parsePostSendResponse: { response in
            return try TopicParser.parsePostSendResponse(from: response)
		},
        parsePostKarmaHistory: { response in
            return try TopicParser.parsePostKarmaHistory(from: response)
        },
        parseTemplatePreview: { response in
            return try FormParser.parseTemplatePreview(from: response)
        },
        parseTemplateSend: { response in
            return try FormParser.parseTemplateSend(from: response)
        },
        parseSearch: { response in
            return try SearchParser.parse(from: response)
        },
        parseSearchUsers: { response in
            return try SearchUsersParser.parse(from: response)
        },
        parseWriteForm: { response in
            return try FormParser.parse(from: response)
        },
        parseUnread: { response in
            return try UnreadParser.parse(from: response)
        },
        parseQmsList: { response in
            return try QMSListParser.parse(from: response)
        },
        parseQmsUser: { response in
            return try QMSUserParser.parse(from: response)
        },
        parseQmsChat: { response in
            return try QMSChatParser.parse(from: response)
        },
        parseDeviceBrands: { response in
            return try DevDBParser.parseDeviceBrands(from: response)
        },
        parseDeviceVendor: { response in
            return try DevDBParser.parseDeviceVendor(from: response)
        },
        parseDeviceSpecifications: { response in
            return try DevDBParser.parse(from: response)
        },
        parseTicketsList: { response in
            return try TicketParser.parseTicketsList(from: response)
        },
        parseTicket: { response in
            return try TicketParser.parse(from: response)
        },
        parseChangeTicketStatus: { response in
            return try TicketParser.parseChangeTicketStatus(from: response)
        },
        parseTicketStatusHistory: { response in
            return try TicketParser.parseTicketStatusHistory(from: response)
        }
    )
}

// MARK: - Extensions

extension DependencyValues {
    public var parsingClient: ParsingClient {
        get { self[ParsingClient.self] }
        set { self[ParsingClient.self] = newValue }
    }
}

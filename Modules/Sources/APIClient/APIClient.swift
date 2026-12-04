//
//  APIClient.swift
//
//
//  Created by Ilia Lubianoi on 30.06.2024.
//

import Foundation
import Combine
import PDAPI
import Models
import ParsingClient
import CacheClient
import ComposableArchitecture
import PersistenceKeys

public typealias APIConnectionState = ConnectionState
public typealias UploadRequest = PDAPI.UploadRequest
public typealias UploadProgressStatus = PDAPI.UploadProgressStatus
public typealias PDAPIDocument = PDAPI.Document
public typealias PDAPIError = APIError

// MARK: - Client

@DependencyClient
public struct APIClient: Sendable {
    
    // Common
    public var connect: @Sendable (_ inBackground: Bool) async throws -> Void
    public var disconnect: @Sendable () async -> Void
    public var setLogResponses: @Sendable (_ type: ResponsesLogType) async -> Void
    public var notify: @Sendable (_ token: String, _ settings: NotificationsSettings2, _ isDebug: Bool) async throws -> Bool
    
    // Articles
    public var getArticlesList: @Sendable (_ offset: Int, _ amount: Int) async throws -> [ArticlePreview]
    public var getArticle: @Sendable (_ id: Int, _ policy: CachePolicy) async throws -> AsyncThrowingStream<Article, any Error>
    public var likeComment: @Sendable (_ articleId: Int, _ commentId: Int) async throws -> Bool
    public var hideComment: @Sendable (_ articleId: Int, _ commentId: Int) async throws -> Bool
    public var replyToComment: @Sendable (_ articleId: Int, _ parentId: Int, _ message: String) async throws -> CommentResponseType
    public var voteInPoll: @Sendable (_ pollId: Int, _ selections: [Int]) async throws -> Bool
    
    // Auth
    public var getCaptcha: @Sendable () async throws -> URL
    public var authorize: @Sendable (_ login: String, _ password: String, _ hidden: Bool, _ captcha: Int) async throws -> AuthResponse
    public var logout: @Sendable () async throws -> Void
    
    // User
    public var getUser: @Sendable (_ userId: Int, _ policy: CachePolicy) async throws -> AsyncThrowingStream<User, any Error>
    public var editUserProfile: @Sendable (_ request: UserProfileEditRequest) async throws -> Bool
    public var addUserNote: @Sendable (_ userId: Int, _ content: String) async throws -> UserNoteResponse
    public var getReputationVotes: @Sendable (_ data: ReputationVotesRequest) async throws -> ReputationVotes
    public var modifyReputation: @Sendable (_ id: Int, _ type: ReputationModifyActionType) async throws -> Bool
    public var changeReputation: @Sendable (_ data: ReputationChangeRequest) async throws -> ReputationChangeResponseType
    public var updateUserAvatar: @Sendable (_ userId: Int, _ image: Data) async throws -> UserAvatarResponseType
    public var updateUserDevice: @Sendable (_ userId: Int, _ action: UserDeviceAction, _ fullTag: String, _ isPrimary: Bool) async throws -> Bool
    
    public var getUserPunishmentTemplates: @Sendable (_ forId: Int, _ userId: Int) async throws -> [UserPunishmentCategory]
    public var applyUserPunishment: @Sendable (_ data: UserPunishmentApplyRequest) async throws -> UserPunishmentApplyResponse
    public var cancelUserPunishment: @Sendable (_ userId: Int, _ reason: String) async throws -> Bool
    
    // Bookmarks
    public var getBookmarksList: @Sendable () async throws -> [Bookmark]
    public var addBookmark: @Sendable (_ parentId: Int, _ name: String, _ format: Bookmark.Format) async throws -> Bool
    public var deleteBookmark: @Sendable (_ bookmark: Bookmark) async throws -> Bool
    public var modifyBookmark: @Sendable (_ bookmark: Bookmark, _ parentId: Int, _ name: String) async throws -> Bool
    
    // Forum
    public var getForumsList: @Sendable (_ policy: CachePolicy) async throws -> AsyncThrowingStream<[ForumInfo], any Error>
    public var getForum: @Sendable (_ id: Int, _ page: Int, _ perPage: Int, _ policy: CachePolicy) async throws -> AsyncThrowingStream<Forum, any Error>
    public var getForumStat: @Sendable (_ id: Int) async throws -> ForumStat
    public var getForumEventLog: @Sendable (_ id: Int, _ type: ForumEventLogType) async throws -> [ForumEventLog]
    public var jumpForum: @Sendable (_ request: JumpForumRequest) async throws -> ForumJump
    public var markRead: @Sendable (_ id: Int, _ isTopic: Bool) async throws -> Bool
    public var getAnnouncement: @Sendable (_ id: Int) async throws -> Announcement
    public var getTopic: @Sendable (_ id: Int, _ page: Int, _ perPage: Int, _ postsFilter: TopicPostsFilter) async throws -> Topic
    public var modifyForum: @Sendable (_ ids: [Int], _ type: ForumModifyType, _ isUndo: Bool) async throws -> Bool
    public var moveTopics: @Sendable (_ ids: [Int], _ toForumId: Int, _ saveLink: Bool) async throws -> Bool
    public var mergeTopics: @Sendable (_ ids: [Int], _ targetId: Int) async throws -> Int
    public var editTopic: @Sendable (_ data: TopicEditRequest) async throws -> TopicEditResponse
    public var getTopicViewers: @Sendable (_ id: Int) async throws -> TopicViewers
    public var setTopicCurator: @Sendable (_ topicId: Int, _ userId: Int, _ reason: String) async throws -> Bool
    public var getTemplate: @Sendable (_ request: ForumTemplateRequest, _ isTopic: Bool) async throws -> [FormFieldType]
    public var sendTemplate: @Sendable (_ id: Int, _ content: PDAPIDocument, _ isTopic: Bool) async throws -> TemplateSend
    public var getHistory: @Sendable (_ offset: Int, _ perPage: Int) async throws -> History
    public var getMentions: @Sendable (_ showPosts: Bool, _ offset: Int, _ perPage: Int) async throws -> Mentions
    public var previewPost: @Sendable (_ request: PostPreviewRequest) async throws -> PreviewResponse
    public var previewTemplate: @Sendable (_ id: Int, _ content: PDAPIDocument, _ isTopic: Bool) async throws -> PreviewResponse
    public var sendPost: @Sendable (_ request: PostRequest) async throws -> PostSendResponse
    public var editPost: @Sendable (_ request: PostEditRequest) async throws -> PostSendResponse
    public var movePosts: @Sendable (_ ids: [Int], _ toTopicId: Int) async throws -> Bool
    public var postKarma: @Sendable (_ postId: Int, _ isUp: Bool) async throws -> Bool
    public var postKarmaHistory: @Sendable (_ postId: Int) async throws -> [PostKarmaVote]
    public var voteInTopicPoll: @Sendable (_ topicId: Int, _ selections: [[Int]]) async throws -> Bool
    
    // Favorites
    public var getFavorites: @Sendable (_ request: FavoritesRequest, _ policy: CachePolicy) async throws -> AsyncThrowingStream<Favorite, any Error>
    public var setFavorite: @Sendable (_ request: SetFavoriteRequest) async throws -> Bool
    public var notifyFavorite: @Sendable (_ request: NotifyFavoriteRequest) async throws -> Bool
    public var readAllFavorites: @Sendable () async throws -> Bool
    
    // Extra
    public var getUnread: @Sendable (_ type: UnreadType) async throws -> Unread
    public var getAttachment: @Sendable (_ id: Int) async throws -> URL
    public var sendReport: @Sendable (_ request: ReportRequest) async throws -> ReportResponseType
    
    // QMS -> MOVED TO QMSCLIENT

    // Search
    public var search: @Sendable (_ request: SearchRequest) async throws -> SearchResponse
    public var searchUsers: @Sendable (_ request: SearchUsersRequest) async throws -> SearchUsersResponse
    
    // DevDB
    public var deviceBrands: @Sendable (_ type: DeviceType) async throws -> DeviceVendorsList
    public var deviceVendor: @Sendable (_ name: String, _ type: DeviceType) async throws -> DeviceVendor
    public var deviceSpecifications: @Sendable (_ tag: String, _ subTag: String) async throws -> DeviceSpecifications
    
    // STREAMS
    public var connectionState: @Sendable () -> AsyncStream<ConnectionState> = { .finished }
    public var notificationStream: @Sendable () -> AsyncStream<String> = { .finished }
    
    // UPLOAD
    public var upload: @Sendable (UploadRequest) async -> AsyncThrowingStream<UploadProgressStatus, any Error> = { _ in .finished() }
}

// MARK: - Dependency Key

extension APIClient: DependencyKey {
    
    public static let api = API()
    
    // MARK: - Live Value
    
    public static var liveValue: APIClient {
        @Dependency(\.cacheClient) var cache
        @Dependency(\.parsingClient) var parser

        return APIClient(
            
            // MARK: - Common
            
            connect: { inBackground in
                @Shared(.userSession) var userSession
                @Shared(.appSettings) var appSettings
                if let userSession {
                    let request = AuthRequest(memberId: userSession.userId, token: userSession.token, hidden: userSession.isHidden)
                    try await api.connect(as: .account(data: request), inBackground: inBackground, route: appSettings.backupServer ? .backup : .primary)
                } else {
                    try await api.connect(as: .anonymous, route: appSettings.backupServer ? .backup : .primary)
                }
            },
            
            disconnect: {
                await api.disconnect()
            },
            
            setLogResponses: { type in
                await api.setLogResponses(to: type)
            },
            
            notify: { token, settings, isDebug in
                let response = try await api.send(CommonCommand.notify(
                    token: token,
                    a: settings.rawValue,
                    b: isDebug ? 0x0103 : 3
                ))
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            // MARK: - Articles
            
            getArticlesList: { offset, amount in
                let response = try await api.send(SiteCommand.articlesList(offset: offset, amount: amount))
                return try await parser.parseArticlesList(response)
            },
            
            getArticle: { id, policy in
                fetch(
                    getCache: { await cache.getArticle(id) },
                    setCache: { await cache.setArticle($0) },
                    remote: {
                        let command = SiteCommand.article(id: id)
                        let response = try await api.send(command)
                        return try await parser.parseArticle(response)
                    },
                    policy: policy
                )
            },
            
            likeComment: { articleId, commentId in
                let response = try await api.send(SiteCommand.articleCommentLike(articleId: articleId, commentId: commentId))
                return Int(response.getResponseStatus()) == 0
            },
            
            hideComment: { articleId, commentId in
                let response = try await api.send(SiteCommand.articleCommentHide(articleId: articleId, commentId: commentId))
                // Getting 3 on liked comment
                return Int(response.getResponseStatus()) == 0
            },
            
            replyToComment: { articleId, parentId, message in
                let response = try await api.send(SiteCommand.articleComment(articleId: articleId, parentId: parentId, msg: message))
                let responseAsInt = Int(response.getResponseStatus())!
                if CommentResponseType.codes.contains(responseAsInt) {
                    return CommentResponseType(rawValue: responseAsInt) ?? .unknown
                } else {
                    return CommentResponseType.success
                }
            },
            
            voteInPoll: { pollId, selections in
                let response = try await api.send(SiteCommand.vote(pollId: pollId, selections: selections))
                let responseAsInt = Int(response.getResponseStatus())!
                return responseAsInt == 0
            },
            
            // MARK: - Auth
            
            getCaptcha: {
                let request = LoginRequest(name: "", password: "", hidden: false)
                let response = try await api.send(AuthCommand.login(data: request))
                return try await parser.parseCaptchaUrl(response)
            },
            
            authorize: { login, password, hidden, captcha in
                let request = LoginRequest(name: login, password: password, hidden: hidden, captcha: captcha)
                let response = try await api.send(AuthCommand.login(data: request))
                return try await parser.parseLogin(response)
            },
            
            logout: {
                let request = AuthRequest(memberId: 0, token: "", hidden: false)
                _ = try await api.send(AuthCommand.auth(data: request))
            },
            
            // MARK: - User
            
            getUser: { userId, policy in
                fetch(
                    getCache: { cache.getUser(userId) },
                    setCache: { await cache.setUser($0) },
                    remote: {
                        let command = MemberCommand.info(memberId: userId)
                        let response = try await api.send(command)
                        return try await parser.parseUser(response)
                    },
                    policy: policy
                )
            },
            editUserProfile: { request in
                let command = MemberCommand.profile(
                    data: MemberProfileRequest(
                        memberId: request.userId,
                        city: request.city,
                        gender: request.transferGender,
                        status: request.status,
                        about: request.about,
                        signature: request.signature,
                        birthday: request.birthdayDate
                    )
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            addUserNote: { userId, message in
                let command = MemberCommand.notice(memberId: userId, message: message)
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return UserNoteResponse(rawValue: status)
            },
            getReputationVotes: { request in
                let command = MemberCommand.reputationVotes(data: MemberReputationVotesRequest(
                    memberId: request.userId,
                    type: request.transferType,
                    offset: request.offset,
                    count: request.amount
                ))
                let response = try await api.send(command)
                return try await parser.parseReputationVotes(response)
            },
            
            modifyReputation: { id, type in
                let command = MemberCommand.reputation(data: MemberReputationRequest(
                    memberId: 0,
                    action: type.transferType,
                    postId: id,
                    reason: ""
                ))
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            changeReputation: { request in
                let command = MemberCommand.reputation(data: MemberReputationRequest(
                    memberId: request.userId,
                    action: request.transferVoteType,
                    postId: request.transferContentType,
                    reason: request.reason
                ))
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return ReputationChangeResponseType(rawValue: status)
            },
            updateUserAvatar: { userId, image in
                let command = MemberCommand.avatar(memberId: userId, avatar: image)
                let response = try await api.send(command)
                return try await parser.parseAvatarUrl(response: response)
            },
            updateUserDevice: { userId, action, fullTag, isPrimary in
                let action: MemberDeviceRequest.Action = switch action {
                case .add:    .add
                case .modify: .modify
                case .remove: .remove
                }
                let command = MemberCommand.device(data: MemberDeviceRequest(
                    memberId: userId,
                    action: action,
                    fullTag: fullTag,
                    primary: isPrimary
                ))
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            getUserPunishmentTemplates: { forId, userId in
                let command = MemberCommand.Punishment.templates(forId: forId, memberId: userId)
                let response = try await api.send(command)
                return try await parser.parseUserPunishmentTemplates(response)
            },
            applyUserPunishment: { data in
                let command = MemberCommand.Punishment.apply(data: MemberPunishmentApplyRequest(
                    memberId: data.userId,
                    subjectId: data.subjectId,
                    reason: data.template.reason,
                    message: data.template.message,
                    flag: data.template.flag.rawValue,
                    premod: data.template.premoderationHours,
                    readOnly: data.template.readOnlyHours,
                    violationCategory: data.categoryId,
                    violationType: data.template.id
                ))
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return UserPunishmentApplyResponse(rawValue: status) ?? .noAccess
            },
            cancelUserPunishment: { userId, reason in
                let command = MemberCommand.Punishment.cancel(memberId: userId, reason: reason)
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            // MARK: - Bookmarks
            
            getBookmarksList: {
                let response = try await api.send(MemberCommand.Bookmarks.list)
                return try await parser.parseBookmarksList(response)
            },
            addBookmark: { parentId, name, format in
                let request = BookmarkRequest(
                    parentId: parentId,
                    name: name,
                    number: 0,
                    format: format.asRequestFormat,
                    isDeleted: false
                )
                let response = try await api.send(MemberCommand.Bookmarks.add(data: request))
                return Int(response.getResponseStatus()) == 0
            },
            deleteBookmark: { bookmark in
                let request = BookmarkRequest(
                    parentId: bookmark.parentId,
                    name: bookmark.name,
                    number: bookmark.number,
                    format: bookmark.format.asRequestFormat,
                    isDeleted: true
                )
                let response = try await api.send(MemberCommand.Bookmarks.modify(id: bookmark.id, data: request))
                return Int(response.getResponseStatus()) == 0
            },
            modifyBookmark: { bookmark, parentId, name in
                let request = BookmarkRequest(
                    parentId: parentId,
                    name: name,
                    number: bookmark.number,
                    format: bookmark.format.asRequestFormat,
                    isDeleted: false
                )
                let response = try await api.send(MemberCommand.Bookmarks.modify(id: bookmark.id, data: request))
                return Int(response.getResponseStatus()) == 0
            },
            
            // MARK: - Forum
            
            getForumsList: { policy in
                fetch(
                    getCache: { await cache.getForumsList() },
                    setCache: { await cache.setForumsList($0) },
                    remote: {
                        let response = try await api.send(ForumCommand.list)
                        return try await parser.parseForumsList(response)
                    },
                    policy: policy
                )
            },
            
            getForum: { id, offset, perPage, policy in
                fetch(
                    getCache: { await cache.getForum(id) },
                    setCache: { await cache.setForum(id, $0) },
                    remote: {
                        let command = ForumCommand.view(id: id, offset: offset, itemsPerPage: perPage)
                        let response = try await api.send(command)
                        return try await parser.parseForum(response)
                    },
                    policy: policy
                )
            },
            
            getForumStat: { id in
                let command = ForumCommand.info(id: id)
                let response = try await api.send(command)
                return try await parser.parseForumStat(response)
            },
            
            getForumEventLog: { id, type in
                let command = ForumCommand.eventLog(type: type.rawValue, id: id)
                let response = try await api.send(command)
                return try await parser.parseForumEventLog(response)
            },
            
            jumpForum: { request in
                let command = ForumCommand.jump(data: ForumJumpRequest(
                    type: request.transferType,
                    postId: request.postId,
                    postsFilter: request.postsFilter.rawValue,
                    topicId: request.topicId
                ))
                let response = try await api.send(command)
                return try await parser.parseForumJump(response)
            },
            
            markRead: { id, isTopic in
                let command = ForumCommand.markRead(ids: [id], isTopics: isTopic)
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            getAnnouncement: { id in
                let response = try await api.send(ForumCommand.announcement(linkId: id))
                return try await parser.parseAnnouncement(response)
            },
            
            getTopic: { id, offset, perPage, postsFilter in
                let request = TopicRequest(
                    id: id,
                    offset: offset,
                    itemsPerPage: perPage,
                    showPostMode: postsFilter.rawValue
                )
                let response = try await api.send(ForumCommand.Topic.view(data: request))
                return try await parser.parseTopic(response)
            },
            modifyForum: { ids, type, isUndo in
                let command = ForumCommand.modify(
                    ids: ids,
                    type: type.transfer,
                    isUndo: isUndo
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            moveTopics: { ids, toForumId, saveLink in
                let command = ForumCommand.Topic.move(
                    ids: ids,
                    toForumId: toForumId,
                    saveLink: saveLink
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            mergeTopics: { ids, targetId in
                let command = ForumCommand.Topic.merge(
                    ids: ids,
                    targetId: targetId
                )
                let response = try await api.send(command)
                let topicId = Int(response.getResponseComponent(number: 2))!
                return topicId
            },
            editTopic: { data in
                let request = PDAPI.TopicEditRequest(
                    id: data.id,
                    title: data.title,
                    description: data.description,
                    poll: data.poll
                )
                let response = try await api.send(ForumCommand.Topic.edit(data: request))
                let status = Int(response.getResponseStatus())!
                return TopicEditResponse(rawValue: status)
            },
            getTopicViewers: { topicId in
                let command = MemberCommand.sessions(
                    pageType: .topic,
                    pageId: topicId
                )
                let response = try await api.send(command)
                return try await parser.parseTopicViewers(response)
            },
            setTopicCurator: { topicId, userId, reason in
                let command = ForumCommand.Topic.curator(
                    topicIds: [topicId],
                    memberId: userId,
                    reason: reason
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            getTemplate: { request, isTopic in
                let command = ForumCommand.template(
                    type: isTopic ? .topic(forumId: request.id) : .post(topicId: request.id),
                    action: request.action.transferType
                )
                let response = try await api.send(command)
                return try await parser.parseWriteForm(response)
            },
            sendTemplate: { id, content, isTopic in
                let command = ForumCommand.template(
                    type: isTopic ? .topic(forumId: id) : .post(topicId: id),
                    action: .send(content)
                )
                let response = try await api.send(command)
                return try await parser.parseTemplateSend(response: response)
            },
            
			getHistory: { offset, perPage in
                let response = try await api.send(MemberCommand.history(page: offset, perPage: perPage))
                return try await parser.parseHistory(response)
			},
            
            getMentions: { showPosts, offset, perPage in
                let response = try await api.send(MemberCommand.mention(showPosts: showPosts, offset: offset, itemsPerPage: perPage))
                return try await parser.parseMentions(response)
            },
            
            previewPost: { request in
                let command = ForumCommand.Post.preview(data: PostSendRequest(
                    topicId: request.post.topicId,
                    content: request.post.content,
                    attaches: request.post.attachments,
                    flag: request.post.flag
                ), postId: request.id)
                let response = try await api.send(command)
                return try await parser.parsePostPreview(response)
            },
            previewTemplate: { id, content, isTopic in
                let command = ForumCommand.template(
                    type: isTopic ? .topic(forumId: id) : .post(topicId: id),
                    action: .preview(content)
                )
                let response = try await api.send(command)
                return try await parser.parseTemplatePreview(response: response)
            },
            
            sendPost: { request in
                let command = ForumCommand.Post.send(data: PostSendRequest(
                    topicId: request.topicId,
                    content: request.content,
                    attaches: request.attachments,
                    flag: request.flag
                ))
                let response = try await api.send(command)
                return try await parser.parsePostSendResponse(response)
            },
            
            editPost: { request in
                let command = ForumCommand.Post.edit(
                    data: PostSendRequest(
                        topicId: request.data.topicId,
                        content: request.data.content,
                        attaches: request.data.attachments,
                        flag: request.data.flag
                    ),
                    postId: request.postId,
                    reason: request.reason
                )
                let response = try await api.send(command)
                return try await parser.parsePostSendResponse(response)
			},
            
            movePosts: { ids, toTopicId in
                let command = ForumCommand.Post.move(ids: ids, toTopicId: toTopicId)
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            postKarma: { id, isUp in
                let command = ForumCommand.Post.karma(
                    postId: id,
                    action: isUp ? .plus : .minus
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            postKarmaHistory: { postId in
                let command = ForumCommand.Post.karma(postId: postId, action: .history)
                let response = try await api.send(command)
                return try await parser.parsePostKarmaHistory(response)
            },
            
            voteInTopicPoll: { topicId, selections in
                let command = ForumCommand.Topic.Poll.vote(topicId: topicId, selections: selections)
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            // MARK: - Favorites
            
            getFavorites: { request, policy in
                fetch(
                    getCache: { await cache.getFavorites() },
                    setCache: { await cache.setFavorites($0) },
                    remote: {
                        let command = MemberCommand.Favorites.list(
                            sort: request.transferSort,
                            offset: request.offset,
                            perPage: request.perPage
                        )
                        let response = try await api.send(command)
                        let favorites = try await parser.parseFavorites(response)
                        await cache.setFavorites(favorites)
                        return favorites
                    },
                    policy: policy
                )
            },
            
            setFavorite: { request in
                let command = MemberCommand.Favorites.modify(
                    ids: [request.id],
                    type: request.transferType,
                    action: request.transferAction
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            notifyFavorite: { request in
                let command = MemberCommand.Favorites.notify(
                    id: request.id,
                    flag: request.flag,
                    new: request.transferType
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            readAllFavorites: {
                let response = try await api.send(MemberCommand.Favorites.readAll)
                let status = Int(response.getResponseStatus())!
                return status == 0
            },
            
            // MARK: - Extra
            
            getUnread: { type in
                let command = if case .category(let type, let value) = type {
                    CommonCommand.syncUnread(timestamp: 0, type: type.rawValue, value: value)
                } else {
                    CommonCommand.syncUnread(timestamp: 0, type: 0, value: 0)
                }
                let response = try await api.send(command)
                return try await parser.parseUnread(response)
            },
            
            getAttachment: { id in
                let stream = fetch(
                    getCache: { cache.getAttachmentURL(id) },
                    setCache: { cache.setAttachmentURL(id, $0) },
                    remote: {
                        let response = try await api.send(ForumCommand.attachmentDownloadUrl(id: id))
                        let urlString = String(response.dropFirst(10).dropLast(2))
                        return URL(string: urlString)!
                    },
                    policy: .cacheOrLoad
                )
                for try await url in stream { return url } // I was too lazy to conform to AsyncStream on callsite
                throw NSError(domain: "APIClient.getAttachment", code: 0)
            },
            
            sendReport: { request in
                let command = CommonCommand.report(
                    code: request.transferType,
                    id: request.id,
                    message: request.message
                )
                let response = try await api.send(command)
                let status = Int(response.getResponseStatus())!
                return ReportResponseType(rawValue: status)
            },

			// MARK: - Search

            search: { request in
                let command = SearchCommand.content(
                    on: request.transferOn,
                    authors: request.transferAuthors,
                    text: request.text,
                    sort: request.transferSort,
                    offset: request.offset,
                    amount: request.amount
                )
                let response = try await api.send(command)
                return try await parser.parseSearch(response)
            },
            searchUsers: { request in
                let command = SearchCommand.members(
                    term: request.term,
                    offset: request.offset,
                    number: request.number
                )
                let response = try await api.send(command)
                return try await parser.parseSearchUsers(response)
            },
            
            // MARK: - Device Specs
            
            deviceBrands: { type in
                let command = DeviceCommand.type(typeCode: type.transferType)
                let response = try await api.send(command)
                return try await parser.parseDeviceBrands(response)
            },
            deviceVendor: { name, type in
                let command = DeviceCommand.vendor(
                    typeCode: type.transferType,
                    vendorCode: name
                )
                let response = try await api.send(command)
                return try await parser.parseDeviceVendor(response)
            },
            deviceSpecifications: { tag, subTag in
                let command = DeviceCommand.entry(tag: tag, subTag: subTag)
                let response = try await api.send(command)
                return try await parser.parseDeviceSpecifications(response: response)
            },
            
            // MARK: - Streams
            
            connectionState: {
                return api.stateStream
            },
            
            notificationStream: {
                return api.notificationStream
            },
            
            // MARK: - Upload
            
            upload: { request in
                return await api.upload(request: request)
            }
        )
    }
    
    // MARK: - Preview Value
    
    public static var previewValue: APIClient {
        APIClient(
            connect: { _ in },
            disconnect: { },
            setLogResponses: { _ in },
            notify: { _, _, _ in
                return true
            },
            getArticlesList: { _, _ in
                return Array(repeating: .mock, count: 30)
            },
            getArticle: { _, _ in
                AsyncThrowingStream { $0.yield(.mock) }
            },
            likeComment: { _, _ in
                return true
            },
            hideComment: { _, _ in
                return true
            },
            replyToComment: { _, _, _ in
                return .success
            },
            voteInPoll: { _, _ in
                return true
            },
            getCaptcha: {
                try await Task.sleep(for: .seconds(2))
                return URL(string: "https://github.com/SubvertDev/ForPDA/raw/main/Images/logo.png")!
            },
            authorize: { _, _, _, _ in
                try await Task.sleep(for: .seconds(2))
                return .success(userId: -1, token: "preview_token")
            },
            logout: {
                try await Task.sleep(for: .seconds(1))
            },
            getUser: { _, _ in
                AsyncThrowingStream { cont in
                    _ = Task {
                        try await Task.sleep(for: .seconds(2))
                        cont.yield(.mock)
                        cont.finish()
                    }
                }
            },
            editUserProfile: { _ in
                return true
            },
            addUserNote: { _, _ in
                return .success
            },
            getReputationVotes: { _ in
                return .mock
            },
            modifyReputation: { _, _ in
                return true
            },
            changeReputation: { _ in
                return .success
            },
            updateUserAvatar: { _, _ in
                return .success(URL(string: "https://github.com/SubvertDev/ForPDA/raw/main/Images/logo.png")!)
            },
            updateUserDevice: { _, _, _, _ in
                return true
            },
            getUserPunishmentTemplates: { _, _ in
                return [.mockLight, .mockHigh]
            },
            applyUserPunishment: { _ in
                return .success
            },
            cancelUserPunishment: { _, _ in
                return true
            },
            getBookmarksList: {
                return [.mockFolder, .mockSubFolder, .mockArticle, .mockForum, .mockUser]
            },
            addBookmark: { _, _, _ in
                return true
            },
            deleteBookmark: { _ in
                return true
            },
            modifyBookmark: { _, _, _ in
                return true
            },
            getForumsList: { _ in
                return .finished()
            },
            getForum: { _, _, _, _ in
                let (stream, continuation) = AsyncThrowingStream.makeStream(of: Forum.self)
                continuation.yield(with: .success(.mock))
                return stream
            },
            getForumStat: { _ in
                return .mock
            },
            getForumEventLog: { _, type in
                switch type {
                case .post:  return .mockPost
                case .topic: return .mockTopic
                }
            },
            jumpForum: { _ in
                return .mock
            },
            markRead: { _, _ in
                return true
            },
            getAnnouncement: { _ in
                return .mock
            },
            getTopic: { _, _, _, _ in
                return .mock
            },
            modifyForum: { _, _, _ in
                return true
            },
            moveTopics: { _, _, _ in
                return true
            },
            mergeTopics: { _, _ in
                return 1
            },
            editTopic: { _ in
                return .success
            },
            getTopicViewers: { _ in
                return .mock
            },
            setTopicCurator: { _, _, _ in
                return true
            },
            getTemplate: { _, _ in
                return [.mockTitle, .mockRequiredText, .mockRequiredEditor, .mockEditor, .mockUploadBox]
            },
            sendTemplate: { _, _, isTopic in
                return .success(isTopic ? .topic(id: 0) : .post(PostSend(id: 0, topicId: 1, offset: 2)))
            },
			getHistory: { _, _ in
                return .mock
			},
            getMentions: { _, _, _ in
                return .mock
            },
            previewPost: { request in
                return PreviewResponse(content: request.post.content, attachments: [.mock])
            },
            previewTemplate: { _, _, _ in
                return PreviewResponse(content: "content", attachments: [.mock])
            },
            sendPost: { _ in
                return .success(PostSend(id: 0, topicId: 1, offset: 2))
            },
            editPost: { _ in
                return .success(PostSend(id: 0, topicId: 1, offset: 2))
			},
            movePosts: { _, _ in
                return true
            },
            postKarma: { _, _ in
                return true
            },
            postKarmaHistory: { _ in
                return .mock
            },
            voteInTopicPoll: { _, _ in
                return true
            },
            getFavorites: { _, _ in
                let (stream, continuation) = AsyncThrowingStream.makeStream(of: Favorite.self)
                continuation.yield(with: .success(.mock))
                return stream
            },
            setFavorite: { _ in
                return true
            },
            notifyFavorite: { _ in
                return true
            },
            readAllFavorites: {
                return true
            },
            getUnread: { _ in
                return .mock
            },
            getAttachment: { _ in
                return URL(string: "/")!
            },
            sendReport: { _ in
                return .success
            },
            search: { _ in
                return .mock
            },
            searchUsers: { _ in
                return .mock
            },
            deviceBrands: { _ in
                return .mock
            },
            deviceVendor: { _, _ in
                return .mock
            },
            deviceSpecifications: { _, _ in
                return .mock
            },
            connectionState: {
                return .finished
            },
            notificationStream: {
                return .finished
            },
            upload: { _ in
                return .finished()
            }
        )
    }
    
    // MARK: - Test Value
    
    public static let testValue = Self()
    
    // MARK: - Helper methods
    
    private static func fetch<T: Equatable & Sendable>(
        getCache: @Sendable @escaping () async -> T?,
        setCache: @Sendable @escaping (T) async -> Void,
        remote: @Sendable @escaping () async throws -> T,
        policy: CachePolicy
    ) -> AsyncThrowingStream<T, any Error> {
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    defer {
                        continuation.finish()
                    }
                    
                    func loadRemote() async throws -> T {
                        try Task.checkCancellation()
                        let value = try await remote()
                        try Task.checkCancellation()
                        await setCache(value)
                        return value
                    }
                    
                    switch policy {
                    case .skipCache:
                        let remoteValue = try await loadRemote()
                        continuation.yield(remoteValue)
                        
                    case .cacheOrLoad:
                        if let cachedValue = await getCache() {
                            continuation.yield(cachedValue)
                        } else {
                            let remoteValue = try await loadRemote()
                            continuation.yield(remoteValue)
                        }
                        
                    case .cacheAndLoad:
                        let cachedValue = await getCache()
                        if let cachedValue {
                            continuation.yield(cachedValue)
                        }

                        let remoteValue = try await loadRemote()
                        
                        if cachedValue == remoteValue {
                            break
                        }
                        
                        continuation.yield(remoteValue)
                        
                    case .cacheNoLoad:
                        if let cachedValue = await getCache() {
                            continuation.yield(cachedValue)
                        }
                    }
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

// MARK: - Extensions

extension DependencyValues {
    public var apiClient: APIClient {
        get { self[APIClient.self] }
        set { self[APIClient.self] = newValue }
    }
}


extension String {
    func getResponseStatus() -> String {
        return getResponseComponent(number: 1)
    }
    
    func getResponseComponent(number: Int) -> String {
        return self
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .components(separatedBy: ",")[number]
    }
}

// MARK: - Bookmark Format Mapping

private extension Bookmark.Format {
    var asRequestFormat: BookmarkRequest.BookmarkFormat {
        switch self {
        case .folder:
            return .folder
        case let .url(url):
            // Site stores bookmarks with full links
            let absolute = url.scheme == nil ? URL(string: url.absoluteString, relativeTo: Bookmark.baseURL)?.absoluteURL : url
            return .url(url: (absolute ?? url).absoluteString)
        }
    }
}

//
//  TopicParser.swift
//  ForPDA
//
//  Created by Xialtal on 7.09.24.
//

import Foundation
import Models

public struct TopicParser {
    
    // MARK: - Topic
    
    public static func parse(from string: String) throws(ParsingError) -> Topic {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        
        guard let array = try? JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        
        guard let navigation = array[safe: 2] as? [[Any]],
              let id = array[safe: 3] as? Int,
              let name = array[safe: 4] as? String,
              let description = array[safe: 5] as? String,
              let flag = array[safe: 6] as? Int,
              let createdAt = array[safe: 7] as? TimeInterval,
              let authorId = array[safe: 8] as? Int,
              let authorName = array[safe: 9] as? String,
              let curatorId = array[safe: 10] as? Int,
              let curatorName = array[safe: 11] as? String,
              let poll = array[safe: 12] as? [Any],
              let postsCount = array[safe: 13] as? Int,
              let posts = array[safe: 14] as? [[Any]],
              let postTemplates = array[safe: 15] as? [String] else {
            throw ParsingError.failedToCastFields
        }
        
        return Topic(
            id: id,
            name: name.convertCodes(),
            description: description.convertCodes(),
            flag: ForumFlag(rawValue: flag),
            createdAt: Date(timeIntervalSince1970: createdAt),
            authorId: authorId,
            authorName: authorName.convertCodes(),
            curatorId: curatorId,
            curatorName: curatorName.convertCodes(),
            poll: try parsePoll(poll),
            postsCount: postsCount,
            posts: try parsePosts(posts),
            navigation: ForumParser.parseNavigation(navigation),
            postTemplateName: !postTemplates.isEmpty ? postTemplates[safe: 0] : nil
        )
    }
    
    // MARK: - Post Karma History
    
    public static func parsePostKarmaHistory(from string: String) throws (ParsingError) -> [PostKarmaVote] {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        
        guard let array = try? JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        
        guard let votesRaw = array[safe: 2] as? [[Any]] else {
            throw ParsingError.failedToCastFields
        }
        
        return try! votesRaw.map { vote in
            guard let timestamp = vote[safe: 0] as? Int,
                  let userId = vote[safe: 1] as? Int,
                  let nickname = vote[safe: 2] as? String,
                  let vote = vote[safe: 3] as? Int else {
                throw ParsingError.failedToCastFields
            }
            return PostKarmaVote(
                userId: userId,
                nickname: nickname.convertCodes(),
                voteDate: Date(timeIntervalSince1970: TimeInterval(timestamp)),
                vote: vote
            )
        }
    }
    
    // MARK: - Viewers
    
    public static func parseTopicViewers(from string: String) throws (ParsingError) -> TopicViewers {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        
        guard let array = try? JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        
        guard let guestsCount = array[safe: 2] as? Int,
              let hiddenUsersCount = array[safe: 3] as? Int,
              let usersRaw = array[safe: 4] as? [[Any]],
              let users = try? parseTopicViewer(usersRaw) else {
            throw ParsingError.failedToCastFields
        }
        
        return TopicViewers(guestsCount: guestsCount, hiddenUsersCount: hiddenUsersCount, users: users)
    }
    
    private static func parseTopicViewer(_ usersRaw: [[Any]]) throws -> [TopicViewers.SimplifiedUser] {
        return try usersRaw.map { user in
            guard let id = user[safe: 0] as? Int,
                  let name = user[safe: 1] as? String,
                  let group = user[2] as? Int,
                  let isHidden = user[3] as? Int else {
                throw ParsingError.failedToCastFields
            }
            return TopicViewers.SimplifiedUser(
                id: id,
                name: name.convertCodes(),
                group: User.Group(rawValue: group)!,
                isHidden: isHidden != 0
            )
        }
    }
    
    // MARK: - Form
    
    public static func parsePostPreview(from string: String) throws(ParsingError) -> PreviewSendResponse {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        
        guard let array = try? JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        
        guard let status = array[safe: 1] as? Int else {
            throw ParsingError.failedToCastFields
        }
        
        switch status {
        case 0:
            guard let content = array[safe: 2] as? String,
                  let attachmentsRaw = array[safe: 3] as? [[Any]],
                  let attachments = try? AttachmentParser.parseAttachment(attachmentsRaw) else {
                throw ParsingError.failedToCastFields
            }
            return .success(PreviewSend(content: content, attachments: attachments))
            
        default:
            guard case let .failure(error, message) = try? parsePostSendResponse(from: string) else {
                throw ParsingError.failedToCastFields
            }
            return .failure(.post(error, message))
        }
    }
    
    public static func parsePostSendResponse(from string: String) throws(ParsingError) -> PostSendResponse {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }
        
        guard let array = try? JSONSerialization.jsonObject(with: data, options: []) as? [Any] else {
            throw ParsingError.failedToCastDataToAny
        }
        
        guard let statusRaw = array[safe: 1] as? Int else {
            throw ParsingError.failedToCastFields
        }
        
        if statusRaw == 0 {
            guard let id = array[safe: 4] as? Int,
                  let topicId = array[safe: 2] as? Int,
                  let offset = array[safe: 3] as? Int else {
                throw ParsingError.failedToCastFields
            }
            
            let result = PostSend(id: id, topicId: topicId, offset: offset)
            return .success(result)
        } else {
            let message = array[safe: 2] as? String
            let result = PostSendError(rawValue: statusRaw) ?? .unknown
            
            guard message != nil || result != .unknown else {
                throw ParsingError.unknownStatus(statusRaw, nil)
            }

            return .failure(result, message)
        }
    }
    
    // MARK: - Poll
    
    private static func parsePoll(_ array: [Any]) throws(ParsingError) -> Topic.Poll? {
        guard !array.isEmpty else { return nil }
        
        guard let name = array[safe: 0] as? String,
              let totalVotes = array[safe: 1] as? Int,
              let voted = array[safe: 2] as? Int,
              let options = array[safe: 3] as? [[Any]] else {
            throw ParsingError.failedToCastFields
        }
        
        return Topic.Poll(
            name: name.convertCodes(),
            voted: voted != 0,
            totalVotes: totalVotes,
            options: try parsePollOptions(options)
        )
    }
    
    // MARK: - Poll Options
    
    private static func parsePollOptions(_ optionsRaw: [[Any]]) throws(ParsingError) -> [Topic.Poll.Option] {
        var options: [Topic.Poll.Option] = []
        for (optionId, option) in optionsRaw.enumerated() {
            guard let name = option[safe: 0] as? String,
                  let several = option[safe: 1] as? Int,
                  let names = option[safe: 2] as? [String],
                  let votes = option[safe: 3] as? [Int] else {
                throw ParsingError.failedToCastFields
            }
            
            var choices: [Topic.Poll.Choice] = []
            
            for index in votes.indices {
                let choice = Topic.Poll.Choice(
                    id: index,
                    name: names[index].convertCodes(),
                    votes: votes[index]
                )
                choices.append(choice)
            }
            
            let option = Topic.Poll.Option(
                id: optionId,
                name: name.convertCodes(),
                several: several != 0,
                choices: choices
            )
            options.append(option)
        }
        return options
    }
    
    // MARK: - Posts
    
    private static func parsePosts(_ postsRaw: [[Any]]) throws(ParsingError) -> [Post] {
        var posts: [Post] = []
        for post in postsRaw {
            try posts.append(parsePost(post))
        }
        return posts
    }
    
    // MARK: - Post
    
    internal static func parsePost(_ post: [Any]) throws(ParsingError) -> Post {
        guard let id = post[safe: 0] as? Int,
              let flag = post[safe: 1] as? Int,
              let authorId = post[safe: 2] as? Int,
              let authorName = post[safe: 3] as? String,
              let authorGroupId = post[safe: 4] as? Int,
              let authorLastSeenDate = post[safe: 5] as? TimeInterval,
              let authorReputationCount = post[safe: 6] as? Int,
              let createdAt = post[safe: 7] as? TimeInterval,
              let content = post[safe: 8] as? String,
              let authorAvatarUrl = post[safe: 9] as? String,
              let authorSignature = post[safe: 10] as? String,
              let attachments = post[safe: 11] as? [[Any]],
              let karma = post[safe: 12] as? Int else {
            throw ParsingError.failedToCastFields
        }
        
        return Post(
            id: id,
            flag: ForumFlag(rawValue: flag),
            content: content.convertCodes(),
            author: Post.Author(
                id: authorId,
                name: authorName.convertCodes(),
                groupId: authorGroupId,
                avatarUrl: authorAvatarUrl,
                lastSeenDate: Date(timeIntervalSince1970: authorLastSeenDate),
                signature: authorSignature,
                reputationCount: authorReputationCount
            ),
            karma: karma,
            attachments: try AttachmentParser.parseAttachment(attachments),
            createdAt: Date(timeIntervalSince1970: createdAt),
            lastEdit: try parseLastEdit(post)
        )
    }
    
    // MARK: - Last Edit
    
    private static func parseLastEdit(_ post: [Any]) throws(ParsingError) -> Post.LastEdit? {
        if post.count <= 13 {
            return nil
        }
        
        guard let date = post[safe: 13] as? TimeInterval,
              let username = post[safe: 14] as? String,
              let reason = post[safe: 15] as? String,
              let userId = post[safe: 16] as? Int else {
            throw ParsingError.failedToCastFields
        }
       
        return Post.LastEdit(
            userId: userId,
            username: username.convertCodes(),
            reason: reason.convertCodes(),
            date: Date(timeIntervalSince1970: date)
        )
    }
}

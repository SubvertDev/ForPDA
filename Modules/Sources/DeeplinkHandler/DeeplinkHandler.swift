//
//  DeeplinkHandler.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 26.11.2024.
//

import Foundation
import ComposableArchitecture
import AnalyticsClient
import APIClient
import Models
import OSLog

public enum Deeplink {
    case article(id: Int, title: String, imageUrl: URL, scrollToId: Int?)
    case announcement(id: Int)
    case topic(id: Int?, goTo: GoTo, filter: TopicPostsFilter?)
    case forum(id: Int, page: Int)
    case user(id: Int)
    case qms(id: Int)
    case search(SearchResult)
    case device(DeviceGoTo)
    case ticketsList(offset: Int)
    case ticket(Int)
    case eventLog(Int, ForumEventLogType)
    case changeReputation(userId: Int, action: ReputationChangeActionType, content: ReputationChangeContentType, message: String)
}

public struct DeeplinkHandler {
    
    public enum DeeplinkError: Error {
        case noUrlComponents(in: URL)
        case noRegexMatch(in: URL)
        case noMatch(in: URL)
        case badIdOnMatch(in: URL)
        case noComponentsMatch(in: URL)
        case noQueryItems(in: URL)
        case noImageUrl(in: URL)
        case badImageUrl(in: URL)
        case noTitle(in: URL)
        case badTitle(in: URL)
        case badSearchType(type: String, for: String)
        case unknownType(type: String, for: String)
        case noType(of: String, for: String)
        case noDeeplinkAvailable(for: URL)
        case fileDownload(url: URL)
        case externalURL(URL)
    }
    
    @Dependency(\.logger[.deeplink]) private var logger
    @Dependency(\.analyticsClient) private var analytics
    
    public init() {}
    
    // MARK: - Outer To Inner
    
    public func handleOuterToInnerURL(_ url: URL) throws(DeeplinkError) -> Deeplink {
        logger.info("Handling outer deeplink URL: \(url.absoluteString.removingPercentEncoding ?? "encoding error")")
        
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw .noUrlComponents(in: url) }
        
        switch components.host {
        case "article":
            // ID
            let regex = #//([\d]{6})//#
            guard let match = url.absoluteString.firstMatch(of: regex) else { throw .noRegexMatch(in: url) }
            guard let id = Int(match.output.1) else { throw .badIdOnMatch(in: url) }
            
            guard let queryItems = components.queryItems else { throw .noQueryItems(in: url) }
            
            // Image URL
            guard let imageUrlString = queryItems.first(where: { $0.name == "imageUrl"} )?.value else { throw .noImageUrl(in: url) }
            guard let imageUrl = URL(string: imageUrlString) else { throw .badImageUrl(in: url) }
            
            // Title
            guard let titleEncoded = queryItems.first(where: { $0.name == "title"} )?.value else { throw .noTitle(in: url) }
            guard let title = titleEncoded.removingPercentEncoding else { throw .badTitle(in: url) }

            return .article(id: id, title: title, imageUrl: imageUrl, scrollToId: nil)
            
        case "forum":
            guard let id = Int(url.lastPathComponent) else { throw .badIdOnMatch(in: url) }
            if let offset = components.queryItems?.first?.value.flatMap({Int($0)}) {
                @Shared(.appSettings) var appSettings: AppSettings
                let page = getPage(forOffset: offset, userPerPage: appSettings.forumPerPage)
                return .forum(id: id, page: page)
            } else {
                return .forum(id: id, page: 1)
            }
            
        case "announce":
            guard let _ = Int(url.lastPathComponent) else { throw .badIdOnMatch(in: url) } // forumId
            guard let announceId = components.queryItems?.first(where: { $0.name == "st" })?.value.flatMap({Int($0)}) else { throw .badIdOnMatch(in: url) }
            return .announcement(id: announceId)
            
        case "topic":
            guard let id = parseTopicID(url.lastPathComponent) else { throw .badIdOnMatch(in: url) }
            return topic(id: id, url: url, queryItems: components.queryItems ?? [], fromSafari: true)

        case "devdb":
            return try device(path: Array(url.pathComponents.dropFirst()), url: url)

        case "user":
            guard let id = Int(url.lastPathComponent) else { throw .badIdOnMatch(in: url) }
            return .user(id: id)
            
        default:
            throw .noComponentsMatch(in: url)
        }
    }
    
    private func device(path: [String], url: URL) throws(DeeplinkError) -> Deeplink {
        switch path.count {
        case 0:
            return .device(.index)
        case 1:
            if let type = DeviceType(rawValue: path[0]) {
                return .device(.vendorsList(type))
            }
            let tags = path[0].components(separatedBy: ":")
            guard !tags[0].isEmpty else { throw .noDeeplinkAvailable(for: url) }
            return .device(.device(tag: tags[0], subTag: tags.count > 1 ? tags.last : ""))
        case 2:
            guard let type = DeviceType(rawValue: path[0]) else {
                throw .unknownType(type: "DeviceType", for: url.absoluteString)
            }
            return .device(.vendor(tag: path[1], type: type))
        default:
            throw .noDeeplinkAvailable(for: url)
        }
    }

    private func topic(id topicId: Int, url: URL, queryItems: [URLQueryItem], fromSafari: Bool = false) -> Deeplink {
        let postsFilter = TopicPostsFilter(rawValue: queryItems.first(where: { $0.name == "modfilter" })?.value)
        if let viewType = queryItems.first(where: { $0.name == "view" })?.value {
            switch viewType {
            case "findpost":
                // https://4pda.to/forum/index.php?showtopic=123456&view=findpost&p=123456789
                if let value = queryItems.first(where: { $0.name == "p" })?.value,
                   // Some post links include random garbage after the decimal ID, so we need to clean it
                   let postId = Int(value) ?? value.prefixMatch(of: #/[0-9]+/#).flatMap({ Int($0.output) }) {
                    return .topic(id: topicId, goTo: .post(id: postId), filter: postsFilter)
                } else {
                    analytics.capture(DeeplinkError.noType(of: "p", for: url.absoluteString))
                }

            case "getnewpost":
                // https://4pda.to/forum/index.php?showtopic=123456&view=getnewpost
                return .topic(id: topicId, goTo: .unread, filter: postsFilter)

            case "getlastpost":
                // https://4pda.to/forum/index.php?showtopic=673755&view=getlastpost
                return .topic(id: topicId, goTo: .last, filter: postsFilter)

            default:
                analytics.capture(DeeplinkError.unknownType(type: viewType, for: url.absoluteString))
            }
        }

        if fromSafari {
            if let entry = queryItems.first(where: { $0.name == "entry" })?.value.flatMap(Int.init) {
                return .topic(id: topicId, goTo: .post(id: entry), filter: postsFilter)
            }
            if let offset = queryItems.first(where: { $0.name == "st" })?.value.flatMap(Int.init),
               offset >= 0, offset < Int.max {
                @Shared(.appSettings) var appSettings: AppSettings
                let page = getPage(forOffset: offset, userPerPage: appSettings.topicPerPage)
                return .topic(id: topicId, goTo: .page(page), filter: postsFilter)
            }
        }
        return .topic(id: topicId, goTo: .first, filter: postsFilter)
    }

    private func parseTopicID(_ value: String) -> Int? {
        // Links copied from quote can include the sentence's final period
        value.hasSuffix(".") ? Int(value.dropLast()) : Int(value)
    }

    private func getPage(forOffset offset: Int, userPerPage: Int) -> Int {
        return Int(ceil(Double(offset + 1) / Double(userPerPage)))
    }
    
    // MARK: - Inner To Inner
    
    
    public func handleInnerToInnerURL(_ url: URL) throws(DeeplinkError) -> Deeplink {
        let url = URL(string: url.absoluteString.replacingOccurrences(of: "&amp;", with: "&"))!
        
        guard let host = url.host, host == "4pda.to" else { throw .externalURL(url) }
        
        // File download link type
        guard !url.pathComponents.contains("dl") else { throw .fileDownload(url: url) }
        
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { throw .noUrlComponents(in: url) }
        
        if ["/stat/go", "/pages/go/"].contains(components.path),
           let items = components.queryItems,
           let index = items.firstIndex(where: { ($0.name == "u" || $0.name == "url") && $0.value != nil }),
           let destination = items[index].value {
            // queryItems already decoded one layer. Only unwrap a still-encoded web URL.
            guard destination.prefixMatch(of: #/https?%3A%2F%2F/#.ignoresCase()) != nil,
                  let decoded = destination.removingPercentEncoding,
                  var encodedItems = components.percentEncodedQueryItems else { throw .externalURL(url) }

            var redirect = components
            let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            encodedItems[index].value = decoded.addingPercentEncoding(withAllowedCharacters: unreserved)
            redirect.percentEncodedQueryItems = encodedItems
            throw .externalURL(redirect.url ?? url)
        }
        
        // devdb
        
        if url.pathComponents.dropFirst().first == "devdb" {
            return try device(path: Array(url.pathComponents.dropFirst(2)), url: url)
        }

        guard let queryItems = components.queryItems else {
            // Possibly site article (e.g. "https://4pda.to/2026/04/17/455416/apple_zablokirovala_rabotu_telega_na_iphone/")
            let pathItems = components.path.split(separator: "/")
            if pathItems.count == 5, let id = Int(pathItems[3]) {
                return .article(id: id, title: "", imageUrl: URL(string: "/")!, scrollToId: nil)
            } else {
                throw .noQueryItems(in: url)
            }
        }
        
        // site search
        
        if let siteSearchItem = queryItems.first(where: { $0.name == "s" }), let value = siteSearchItem.value, !value.isEmpty,
           (url.pathComponents.count == 0 || url.pathComponents.count == 1) {
            // https://4pda.to/?s=4pda
            let searchText = if let decodedSearchText = value.removingPercentEncoding {
                decodedSearchText
            } else if let decodedSearchText = value.unEscape() {
                decodedSearchText
            } else {
                value
            }
            
            return .search(.init(on: .site, author: nil, text: searchText, sort: .dateDescSort))
        }
        
        // showtopic
        
        if let value = queryItems.first(where: { $0.name == "showtopic" })?.value,
           let topicId = parseTopicID(value) {
            return topic(id: topicId, url: url, queryItems: queryItems)
        }
        
        // showforum
        
        if let forumItem = queryItems.first(where: { $0.name == "showforum" }), let value = forumItem.value, let forumId = Int(value) {
            // https://4pda.to/forum/index.php?showtopic=1104159
            return .forum(id: forumId, page: 1)
        }
        
        if let announcementItem = queryItems.first(where: { $0.name == "act" }), let actType = announcementItem.value {
            switch actType.lowercased() {
            case "stats":
                throw .externalURL(url)

            case "announce":
                // https://4pda.to/forum/index.php?act=announce&f=140&st=238
                 if let announceItem = queryItems.first(where: { $0.name == "st" }), let value = announceItem.value, let announceId = Int(value) {
                     return .announcement(id: announceId)
                 } else {
                     analytics.capture(DeeplinkError.noType(of: "st", for: url.absoluteString))
                 }
                
            case "boardrules":
                // https://4pda.to/forum/index.php?act=boardrules
                return .announcement(id: 0)
                
            case "findpost":
                // https://4pda.to/forum/index.php?act=findpost&pid=136063497
                if let postItem = queryItems.first(where: { $0.name == "pid" }), let value = postItem.value, let postId = Int(value) {
                    return .topic(id: nil, goTo: .post(id: postId), filter: nil)
                } else {
                    analytics.capture(DeeplinkError.noType(of: "pid", for: url.absoluteString))
                }
                
            case "ticket":
                if let ticketItem = queryItems.first(where: { $0.name == "t_id" }), let value = ticketItem.value, let ticketId = Int(value) {
                    // https://4pda.to/forum/index.php?act=ticket&s=thread&t_id=123456
                    return .ticket(ticketId)
                } else {
                    // https://4pda.to/forum/index.php?act=ticket&st=20
                    let offset = if let ticketItem = queryItems.first(where: { $0.name == "st" }),
                                    let value = ticketItem.value, let offset = Int(value) {
                        offset
                    } else { 0 }
                    return .ticketsList(offset: offset)
                }
                
            case "mod":
                // https://4pda.to/forum/index.php?act=mod&code=90&p=2121425241
                if let modItem = queryItems.first(where: { $0.name == "code" }), let value = modItem.value, let code = Int(value) {
                    switch code {
                    case 90: // topic/post event log
                        if let postIdItem = queryItems.first(where: { $0.name == "p" }), let value = postIdItem.value, let postId = Int(value) {
                            return .eventLog(postId, .post)
                        } else if let topicIdItem = queryItems.first(where: { $0.name == "t" }), let value = topicIdItem.value, let topicId = Int(value) {
                            return .eventLog(topicId, .topic)
                        }
                        
                    default:
                        analytics.capture(DeeplinkError.unknownType(type: "code:\(code)", for: url.absoluteString))
                    }
                } else {
                    analytics.capture(DeeplinkError.noType(of: "code", for: url.absoluteString))
                }
                
            case "rep":
                // https://4pda.to/forum/index.php?act=rep&type=win_add&mid=6176341&p=142534362&message=BeautifullEyes
                // https://4pda.to/forum/index.php?act=rep&type=win_minus&mid=6176341&p=142534362
                guard let userIdRaw = queryItems.first(where: { $0.name == "mid" })?.value, let userId = Int(userIdRaw) else {
                    throw .noType(of: "mid", for: url.absoluteString)
                }
                
                if let type = queryItems.first(where: { $0.name == "type" })?.value ?? queryItems.first(where: { $0.name == "view" })?.value {
                    let contentType = if let postIdRaw = queryItems.first(where: { $0.name == "p" })?.value, let postId = Int(postIdRaw) {
                        ReputationChangeContentType.post(id: postId)
                    } else if let commentIdRaw = queryItems.first(where: { $0.name == "c" })?.value, let commentId = Int(commentIdRaw) {
                        ReputationChangeContentType.comment(id: commentId)
                    } else {
                        ReputationChangeContentType.profile
                    }
                    
                    let message = queryItems.first(where: { $0.name == "message" })?.value?.unEscape() ?? ""
                    
                    switch type {
                    case "win_add": // up reputation
                        return .changeReputation(userId: userId, action: .up, content: contentType, message: message)
                        
                    case "win_minus":
                        return .changeReputation(userId: userId, action: .down, content: contentType, message: message)
                        
                    default:
                        analytics.capture(DeeplinkError.unknownType(type: type, for: url.absoluteString))
                    }
                } else {
                    analytics.capture(DeeplinkError.noType(of: "type", for: url.absoluteString))
                }
                
            case "search":
                // https://4pda.to/forum/index.php?act=search&query=4pda&source=all&sort=dd&subforums=1&topics=673847&hl=0
                // https://4pda.to/forum/index.php?act=search&query=Xiaomi+%25E0%25EA%25F1%25E5%25F1%25F1%25F3%25E0%25F0%25FB&username=AirFlare&forums%255B%255D=716&subforums=1&exclude_trash=1&source=top&sort=dd&result=topics
                if let sourceItem = queryItems.first(where: { $0.name == "source" })?.value {
                    let forumSearchIn = ForumSearchIn(rawValue: sourceItem)
                    
                    let searchText = if let searchTextItem = queryItems.first(where: { $0.name == "query" })?.value {
                        if let decodedSearchText = searchTextItem.removingPercentEncoding {
                            decodedSearchText
                        } else if let decodedSearchText = searchTextItem.unEscape() {
                            decodedSearchText
                        } else {
                            searchTextItem
                        }
                    } else {
                        ""
                    }
                    
                    let author: SearchAuthorType? = if let idItem = ["author_id", "username-id"]
                        .compactMap({ name in queryItems.first(where: { $0.name == name })?.value })
                        .compactMap(Int.init)
                        .first {
                        .id(idItem)
                    } else if let usernameItem = queryItems.first(where: { $0.name == "username" })?.value {
                        .name(usernameItem)
                    } else {
                        nil
                    }
                    
                    let sort = if let sortItem = queryItems.first(where: { $0.name == "sort" })?.value {
                        SearchSort(rawValue: sortItem)
                    } else {
                        SearchSort.relevance
                    }
                    
                    let asTopics = if let asTopicsItem = queryItems.first(where: { $0.name == "result" })?.value {
                        asTopicsItem == "topics"
                    } else {
                        false
                    }
                    
                    let noHighlight = if let highlight = queryItems.first(where: { $0.name == "hl" })?.value {
                        highlight == "0"
                    } else {
                        false
                    }
                    
                    let topicIds = queryItems.extractSearchIds(forItem: "topics")
                    let forumIds = queryItems.extractSearchIds(forItem: "forums")
                    
                    let searchOn: SearchOn = if !topicIds.isEmpty {
                        .topic(ids: topicIds, noHighlight: noHighlight)
                    } else {
                        .forum(ids: forumIds, sIn: forumSearchIn, asTopics: asTopics)
                    }
                    
                    return .search(SearchResult(on: searchOn, author: author, text: searchText, sort: sort))
                } else {
                    analytics.capture(DeeplinkError.noType(of: "source", for: url.absoluteString))
                }
                
            default:
                analytics.capture(DeeplinkError.unknownType(type: actType, for: url.absoluteString))
            }
        }
        
        // showuser
        
        if let userItem = queryItems.first(where: { $0.name == "showuser" }), let value = userItem.value, let userId = Int(value) {
            // https://4pda.to/forum/index.php?showuser=1234567
            return .user(id: userId)
        }
        
        throw .noDeeplinkAvailable(for: url)
    }
    
    // MARK: - Inner To Outer
    
    // TODO: Rename to file download case?
    public func handleInnerToOuterURL(_ url: URL) async -> URL {
        let downloadIndex = url.pathComponents.firstIndex(of: "dl")!
        let idString = url.pathComponents[downloadIndex + 2]
        let id = Int(idString)!
        @Dependency(\.apiClient) var apiClient
        let url = try! await apiClient.getAttachment(id)
        return url
    }
    
    // MARK: - Notification
    
    public func handleNotification(_ identifier: String) throws(DeeplinkError) -> Deeplink {
        let split = identifier.split(separator: "-")
        let url = URL(string: "notification://\(identifier)")!
        
        guard let typeString = split.first,     let typeInt = Int(typeString)        else { throw .noDeeplinkAvailable(for: url) }
        guard let idString = split[safe: 1],    let id = Int(idString)               else { throw .noDeeplinkAvailable(for: url) }
        guard let timestampString = split.last, let timestamp = Int(timestampString) else { throw .noDeeplinkAvailable(for: url) }
        
        guard let type = PDANotification.Kind(rawValue: typeInt) else { throw .noDeeplinkAvailable(for: url) }
        
        switch type {
        case .qmsMessage:
            return Deeplink.qms(id: id)
        case .newTopic:
            return Deeplink.forum(id: id, page: 1)
        case .newPost:
            // Currently we don't have id of a post to jump due to limited api
            return Deeplink.topic(id: id, goTo: .unread, filter: nil)
        case .forumMention:
            // Forum mention has topic id in timestamp place
            return Deeplink.topic(id: timestamp, goTo: .post(id: id), filter: nil)
        case .siteMention:
            return Deeplink.article(id: id, title: "", imageUrl: URL(string: "/")!, scrollToId: timestamp)
        }
    }
}

// MARK: - Helpers

extension Array {
    subscript(safe index: Int) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

extension Array where Element == URLQueryItem {
    func extractSearchIds(forItem name: String) -> [Int] {
        return self
            .filter { item -> Bool in
                let isSingleItem = item.name == name
                let isMultiItems = item.name.removingPercentEncoding == "\(name)[]"
                return isSingleItem || isMultiItems
            }
            .compactMap { item -> [Int]? in
                guard let value = item.value else { return nil }
                if value.contains(",") {
                    return value
                        .split(separator: ",")
                        .compactMap { Int(String($0).trimmingCharacters(in: .whitespaces)) }
                } else {
                    return [Int(value) ?? 0]
                }
            }
            .flatMap { $0 }
    }
}

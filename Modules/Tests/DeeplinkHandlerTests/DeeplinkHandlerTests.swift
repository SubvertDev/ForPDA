import DeeplinkHandler
import Foundation
import Testing

struct DeeplinkHandlerTests {
    @Test(arguments: ["123.", "123"])
    func opensWebTopic(_ value: String) throws {
        let url = try #require(URL(string: "https://4pda.to/forum/index.php?showtopic=\(value)"))
        guard case .topic(let id, .first, _) = try DeeplinkHandler().handleInnerToInnerURL(url) else {
            Issue.record("Expected the first page of a topic")
            return
        }
        #expect(id == 123)
    }

    @Test(arguments: ["123.", "123"])
    func opensAppTopic(_ value: String) throws {
        let url = try #require(URL(string: "forpda://topic/\(value)"))
        guard case .topic(let id, .first, _) = try DeeplinkHandler().handleOuterToInnerURL(url) else {
            Issue.record("Expected the first page of a topic")
            return
        }
        #expect(id == 123)
    }

    @Test(arguments: ["entry=456", "st=20&entry=456", "view=findpost&p=456", "view=findpost&p=456abc&st=20"])
    func opensSpecificPost(_ query: String) throws {
        let url = try #require(URL(string: "forpda://topic/123?\(query)"))
        guard case .topic(123, .post(id: 456), nil) = try DeeplinkHandler().handleOuterToInnerURL(url) else {
            Issue.record("Expected post 456 in topic 123")
            return
        }
    }

    @Test
    func preservesTopicViewAndFilter() throws {
        let unread = try #require(URL(string: "forpda://topic/123?st=20&view=getnewpost&modfilter=all-posts"))
        let last = try #require(URL(string: "forpda://topic/123?view=getlastpost&st=20"))
        guard case .topic(123, .unread, .all) = try DeeplinkHandler().handleOuterToInnerURL(unread),
              case .topic(123, .last, nil) = try DeeplinkHandler().handleOuterToInnerURL(last) else {
            Issue.record("Expected explicit navigation to take priority over pagination")
            return
        }
    }

    @Test(arguments: ["forpda://devdb", "https://4pda.to/devdb"])
    func opensDeviceDatabase(_ base: String) throws {
        let handler = DeeplinkHandler()
        func parse(_ path: String) throws -> Deeplink {
            let url = try #require(URL(string: base + path))
            return try url.scheme == "forpda" ? handler.handleOuterToInnerURL(url) : handler.handleInnerToInnerURL(url)
        }
        guard case .device(.index) = try parse("/"),
              case .device(.vendorsList(.phone)) = try parse("/phones/"),
              case .device(.vendor(tag: "apple", type: .phone)) = try parse("/phones/apple"),
              case .device(.device(tag: "apple_iphone_13", subTag: "pro")) = try parse("/apple_iphone_13:pro") else {
            Issue.record("Unexpected DevDB destination")
            return
        }
        #expect(throws: DeeplinkHandler.DeeplinkError.self) { try parse("/unknown/apple") }
    }

    @Test
    func announcementRequiresNamedID() throws {
        let valid = try #require(URL(string: "forpda://announce/140?other=1&st=238"))
        guard case .announcement(238) = try DeeplinkHandler().handleOuterToInnerURL(valid) else {
            Issue.record("Expected announcement 238")
            return
        }
        let invalid = try #require(URL(string: "forpda://announce/140?other=1"))
        #expect(throws: DeeplinkHandler.DeeplinkError.self) {
            try DeeplinkHandler().handleOuterToInnerURL(invalid)
        }
    }

    @Test(arguments: ["12.3", "123..", "123abc"])
    func rejectsInvalidTopicID(_ value: String) throws {
        let webURL = try #require(URL(string: "https://4pda.to/forum/index.php?showtopic=\(value)"))
        let appURL = try #require(URL(string: "forpda://topic/\(value)"))
        #expect(throws: DeeplinkHandler.DeeplinkError.self) {
            try DeeplinkHandler().handleInnerToInnerURL(webURL)
        }
        #expect(throws: DeeplinkHandler.DeeplinkError.self) {
            try DeeplinkHandler().handleOuterToInnerURL(appURL)
        }
    }
}

import DeeplinkHandler
import Foundation
import Testing

struct DeeplinkHandlerTests {
    @Test(arguments: [
        (
            "stat/go?url=https%253A%252F%252Fyoutu.be%252FexampleVideo%253Fsi%253DexampleToken&e=123",
            "stat/go?url=https%3A%2F%2Fyoutu.be%2FexampleVideo%3Fsi%3DexampleToken&e=123"
        ),
        (
            "pages/go/?e=a%2Bb&u=http%253a%252f%252fexample.com%252F%253Fa%253D1%2526b%253D2%2523section",
            "pages/go/?e=a%2Bb&u=http%3A%2F%2Fexample.com%2F%3Fa%3D1%26b%3D2%23section"
        )
    ])
    func normalizesExternalRedirect(_ input: String, _ expected: String) throws {
        try checkRedirect(input, expected: expected)
        try checkRedirect(expected, expected: expected)
    }

    private func checkRedirect(_ input: String, expected: String) throws {
        let url = try #require(URL(string: "https://4pda.to/" + input))
        do {
            _ = try DeeplinkHandler().handleInnerToInnerURL(url)
            Issue.record("Expected an external redirect")
        } catch DeeplinkHandler.DeeplinkError.externalURL(let redirect) {
            #expect(redirect.absoluteString == "https://4pda.to/" + expected)
        }
    }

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

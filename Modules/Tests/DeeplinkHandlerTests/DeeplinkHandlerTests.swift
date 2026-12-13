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

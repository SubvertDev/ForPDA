import APIClient
import Testing

@testable import AnalyticsClient

struct SentryErrorFilterTests {
    @Test(arguments: [
        PDAPIError.bootstrapFailed(underlying: nil),
        .notConnected(state: .disconnected),
        .requestTimedOut(id: 1, timeout: .seconds(5)),
        .transportClosed(underlying: nil),
        .reconnectExhausted(attempts: 3, lastError: nil)
    ])
    func skipsNetworkErrors(_ error: PDAPIError) {
        #expect(SentryErrorFilter.reportableError(error) == nil)
    }

    @Test func keepsActionableErrors() {
        let overflow = SentryErrorFilter.reportableError(PDAPIError.queueOverflow(limit: 10))
        let unauthorized = SentryErrorFilter.reportableError(PDAPIError.uploadNotAuthorized)
        guard case .queueOverflow(limit: 10) = overflow as? PDAPIError,
              case .uploadNotAuthorized = unauthorized as? PDAPIError else {
            Issue.record("Expected queue and upload errors to reach Sentry")
            return
        }
    }

    @Test func removesResponseData() {
        let frame = PDAPIError.malformedFrame(details: "invalid", preview: "private")
        let decoding = PDAPIError.responseDecodingFailed(details: "invalid", payload: "private")
        guard case .malformedFrame("invalid", nil) = SentryErrorFilter.reportableError(frame) as? PDAPIError,
              case .responseDecodingFailed("invalid", nil) = SentryErrorFilter.reportableError(decoding) as? PDAPIError else {
            Issue.record("Expected only diagnostic details to reach Sentry")
            return
        }
    }

    @Test func preservesOtherErrors() {
        struct OtherError: Error {}
        #expect(SentryErrorFilter.reportableError(OtherError()) is OtherError)
    }
}

struct SentryBreadcrumbFilterTests {
    @Test func keepsNamedScreensAndDropsUIKitLifecycle() {
        #expect(AnalyticsClient.shouldKeepBreadcrumb(category: "Screen", url: nil))
        #expect(!AnalyticsClient.shouldKeepBreadcrumb(category: "ui.lifecycle", url: nil))
    }

    @Test func filtersOnlyPostHogRequests() {
        #expect(!AnalyticsClient.shouldKeepBreadcrumb(category: "http", url: "https://us.i.posthog.com/batch"))
        #expect(AnalyticsClient.shouldKeepBreadcrumb(category: "http", url: "https://4pda.to"))
        #expect(AnalyticsClient.shouldKeepBreadcrumb(category: "http", url: nil))
    }
}

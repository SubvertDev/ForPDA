import Models

enum SentryErrorFilter {
    static func reportableError(_ error: any Error) -> (any Error)? {
        guard let policy = error as? any ErrorReportingPolicy else { return error }
        return policy.reportableError
    }
}

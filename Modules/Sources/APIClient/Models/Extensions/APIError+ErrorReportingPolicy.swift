import Models
import PDAPI

extension APIError: @retroactive ErrorReportingPolicy {
    public var reportableError: (any Error)? {
        switch self {
        case .bootstrapFailed, .notConnected, .requestTimedOut, .transportClosed, .reconnectExhausted:
            return nil
        case .queueOverflow, .uploadNotAuthorized:
            return self
        case let .malformedFrame(details, _):
            return APIError.malformedFrame(details: details, preview: nil)
        case let .responseDecodingFailed(details, _):
            return APIError.responseDecodingFailed(details: details, payload: nil)
        @unknown default:
            return self
        }
    }
}

/// An error can opt out of reporting or provide a sanitized replacement.
public protocol ErrorReportingPolicy: Error {
    /// Return nil to keep this error in local logs only.
    var reportableError: (any Error)? { get }
}

//
//  QMSOutgoingMessage.swift
//  QMSClient
//

import Foundation

/// Message the user sent that is not confirmed by the server yet.
public struct QMSOutgoingMessage: Equatable, Sendable, Codable, Identifiable {

    public enum State: String, Equatable, Sendable, Codable {
        case sending
        case failed
        /// Server accepted it, waiting for the dialog sync to bring the real message
        case sent
    }

    public struct Attachment: Equatable, Sendable, Codable {
        public let id: Int
        public let name: String

        public init(id: Int, name: String) {
            self.id = id
            self.name = name
        }
    }

    public let id: UUID
    public let text: String
    public let attachments: [Attachment]
    public let date: Date
    public var state: State

    public init(id: UUID, text: String, attachments: [Attachment], date: Date, state: State) {
        self.id = id
        self.text = text
        self.attachments = attachments
        self.date = date
        self.state = state
    }

    /// Text in the same format as `QMSMessage.processedText`, so it renders the same way
    public var processedText: String {
        let attachmentsText = attachments
            .map { "[attachment=\($0.name),\($0.id)]" }
            .joined(separator: "\n\n")
        if attachmentsText.isEmpty { return text }
        return text.isEmpty ? attachmentsText : attachmentsText + "\n\n" + text
    }
}

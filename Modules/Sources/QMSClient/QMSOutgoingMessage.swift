//
//  QMSOutgoingMessage.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation

/// Message sent from this device that is not in the dialog on the server yet.
public struct QMSOutgoingMessage: Equatable, Sendable, Codable, Identifiable {

    public enum State: String, Equatable, Sendable, Codable {
        case sending
        case failed
        /// Accepted by the server, stays until the next sync brings the real message
        case sent
    }

    public struct Attachment: Hashable, Sendable, Codable {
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
}

//
//  QMSDialogMerge.swift
//  QMSClient
//

import Foundation
import Models

/// Pure merge logic of a dialog page into already known messages.
enum QMSDialogMerge {

    enum PageKind: Equatable, Sendable {
        /// Newest messages of the dialog
        case latest
        /// Messages older than the oldest known message
        case older
    }

    struct Result: Equatable {
        /// Messages sorted from oldest to newest, unique by id
        let messages: [QMSMessage]
        /// Count of messages from the page that were not known before
        let newCount: Int
    }

    /// - Parameters:
    ///   - pageSize: requested page size, used to detect a gap between known messages and the latest page
    static func merge(
        existing: [QMSMessage],
        page: [QMSMessage],
        kind: PageKind,
        pageSize: Int
    ) -> Result {
        var base = existing

        // Latest page is full and doesn't touch known messages, so there may be
        // unknown messages in between. Drop known ones to never show a hole.
        if kind == .latest,
           page.count >= pageSize,
           let oldestInPage = page.map(\.id).min(),
           let newestKnown = existing.map(\.id).max(),
           oldestInPage > newestKnown {
            base = []
        }

        var byId = Dictionary(base.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        var newCount = 0
        for message in page {
            if byId.updateValue(message, forKey: message.id) == nil {
                newCount += 1
            }
        }

        let messages = byId.values.sorted {
            $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date
        }
        return Result(messages: messages, newCount: newCount)
    }
}

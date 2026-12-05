//
//  QMSDialogMerge.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation
import Models

enum QMSDialogMerge {

    enum PageKind: Equatable, Sendable {
        case latest
        case older
    }

    struct Result: Equatable {
        let messages: [QMSMessage]
        /// How many messages of the page were not known before
        let newCount: Int
    }

    static func merge(
        existing: [QMSMessage],
        page: [QMSMessage],
        kind: PageKind,
        pageSize: Int
    ) -> Result {
        var base = existing

        // A full latest page that doesn't overlap known messages means there may be
        // a gap between them. Better to drop the old ones than to show a hole.
        // Pagination will load them again.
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

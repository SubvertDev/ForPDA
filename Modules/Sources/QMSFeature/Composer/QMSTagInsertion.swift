//
//  QMSTagInsertion.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import Foundation

/// A request to wrap the composer selection in a BB tag pair.
///
/// The text view applies it itself: it owns the live text and selection, while the state
/// lags behind until the next view update, and keys typed in between would be lost.
struct QMSTagInsertion: Equatable {

    struct Edit: Equatable {
        let range: NSRange
        let replacement: String
        let selection: NSRange
    }

    /// Changes with every tap, so the same tag twice in a row is applied twice
    let id: Int
    let open: String
    let close: String

    /// Wraps the selection, or puts an empty pair at the caret. The wrapped text stays selected,
    /// so several tags can be applied in a row. Ranges are UTF-16, the way UITextView reports them.
    func edit(in text: String, selection: NSRange) -> Edit {
        let source = text as NSString
        let location = min(max(selection.location, 0), source.length)
        let length = min(max(selection.length, 0), source.length - location)
        let range = NSRange(location: location, length: length)

        return Edit(
            range: range,
            replacement: open + source.substring(with: range) + close,
            selection: NSRange(location: location + (open as NSString).length, length: length)
        )
    }
}

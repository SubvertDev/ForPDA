//
//  BookmarkFormat+Extension.swift
//  ForPDA
//
//  Created by va1mont on 7.12.26.
//

import PDAPI
import Models

extension Bookmark.Format {
    /// Site stores bookmarks with absolute links
    var transferFormat: BookmarkRequest.BookmarkFormat {
        switch self {
        case .folder: .folder
        case let .url(url): .url(url: (absoluteURL ?? url).absoluteString)
        }
    }
}

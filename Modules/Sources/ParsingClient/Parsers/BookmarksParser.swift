//
//  BookmarksParser.swift
//  ForPDA
//
//  Created by Xialtal on 30.11.24.
//

import Foundation
import Models

public struct BookmarksParser {
    public static func parse(from string: String) throws -> [Bookmark] {
        guard let data = string.data(using: .utf8) else {
            throw ParsingError.failedToCreateDataFromString
        }

        let json: Any
        do {
            json = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw ParsingError.failedToSerializeData(error)
        }

        guard let array = json as? [Any], array.count > 4 else {
            throw ParsingError.failedToCastDataToAny
        }

        guard let rawBookmarks = array[4] as? [[Any]] else { return [] }
        return rawBookmarks.compactMap(parseBookmark)
    }

    private enum BookmarkType: Int {
        case link = 0
        case folder = 1
        case system = 2
    }

    /// `[id, updatedAt, isDeleted, type, parentId, number, name, url?]`
    private static func parseBookmark(_ bookmark: [Any]) -> Bookmark? {
        guard bookmark.count > 6,
              let id = bookmark[0] as? Int,
              let updatedAt = bookmark[1] as? TimeInterval,
              let deleted = bookmark[2] as? Int,
              let type = (bookmark[3] as? Int).flatMap(BookmarkType.init),
              let parentId = bookmark[4] as? Int,
              let number = bookmark[5] as? Int,
              let name = bookmark[6] as? String else {
            return nil
        }

        let format: Bookmark.Format
        switch type {
        case .folder:
            format = .folder
        case .link, .system:
            guard bookmark.count > 7, let link = bookmark[7] as? String, let url = makeURL(from: link) else { return nil }
            format = .url(url: url)
        }

        return Bookmark(
            id: id,
            parentId: parentId,
            name: name.convertCodes(),
            number: number,
            format: format,
            updatedAt: Date(timeIntervalSince1970: updatedAt),
            deleted: deleted != 0,
            isSystem: type == .system
        )
    }

    private static func makeURL(from link: String) -> URL? {
        return URL(string: link)
            ?? link.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:))
    }
}

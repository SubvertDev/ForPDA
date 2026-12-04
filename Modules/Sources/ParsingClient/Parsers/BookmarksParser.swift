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

        // Empty bookmarks list may come as an empty array or be absent
        guard let rawBookmarks = array[4] as? [[Any]] else { return [] }

        // Skipping malformed entries instead of failing the whole list
        return rawBookmarks.compactMap(parseBookmark)
    }

    // Bookmark layout: [id, updatedAt, isDeleted, type, parentId, number, name, url]
    // Type: 0 - link, 1 - folder, 2 - default link added by the site (not editable)
    private static func parseBookmark(_ bookmark: [Any]) -> Bookmark? {
        guard bookmark.count > 6,
              let id = bookmark[0] as? Int,
              let updatedAt = bookmark[1] as? TimeInterval,
              let deleted = bookmark[2] as? Int,
              let type = bookmark[3] as? Int,
              let parentId = bookmark[4] as? Int,
              let number = bookmark[5] as? Int,
              let name = bookmark[6] as? String else {
            return nil
        }

        let format: Bookmark.Format
        if type == 1 {
            format = .folder
        } else {
            guard bookmark.count > 7,
                  let link = bookmark[7] as? String,
                  let url = URL(string: link) ?? link.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:)) else {
                return nil
            }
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
            isSystem: type == 2
        )
    }
}

import Foundation
import Models

public struct BookmarksParser {
    public static func parse(from string: String) throws -> [Bookmark] {
        let payload = try JSONSerialization.jsonObject(with: Data(string.utf8))
        guard let data = payload as? [Any], data.count >= 5, data[1] as? Int == 0,
              let rows = data[4] as? [[Any]] else { throw ParsingError.failedToCastFields }
        let base = URL(string: "https://4pda.to/")!
        var links: [Bookmark] = []
        var system = 0
        for row in rows {
            guard row.count >= 4, let kind = row[3] as? Int else { throw ParsingError.failedToCastFields }
            if kind == 2 { system += 1; continue }
            guard kind == 0 || kind == 1, let id = row[0] as? Int, id > 0, let stamp = row[1] as? Double,
                  let flag = row[2] as? Int, flag == 0 || flag == 1 else { throw ParsingError.failedToCastFields }
            let date = Date(timeIntervalSince1970: stamp)
            if flag == 1 {
                links.append(Bookmark(id: id, parentId: 0, name: "", number: 0, format: .removed,
                                      updatedAt: date, deleted: true))
                continue
            }
            guard row.count >= 7, let parent = row[4] as? Int, let order = row[5] as? Int,
                  let name = row[6] as? String else { throw ParsingError.failedToCastFields }
            if kind == 1 {
                links.append(Bookmark(id: id, parentId: parent, name: name, number: order,
                                      format: .folder, updatedAt: date, deleted: false))
                continue
            }
            guard row.count >= 8, let path = row[7] as? String, !path.isEmpty,
                  let url = URL(string: path, relativeTo: base)?.absoluteURL,
                  ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
                  url.user == nil, url.password == nil else { throw ParsingError.failedToCastFields }
            links.append(Bookmark(id: id, parentId: parent, name: name, number: order,
                                  format: .url(url: url), updatedAt: date, deleted: false))
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment["BOOKMARK_STATS"] == "1" {
            print("Shelf rows=\(rows.count) system=\(system) personal=\(links.count)")
        }
        #endif
        return links
    }
}

//
//  Tab.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 13.11.2024.
//

import SwiftUI
import SFSafeSymbols

public enum AppTab: Int, CaseIterable, Sendable, Codable {
    // Declaration order is the order of tabs in tab bar,
    // explicit raw values keep `AppSettings.startPage` stored values valid
    case articles = 0
    case favorites = 1
    case bookmarks = 4
    case forum = 2
    case more = 3
    
    public var iconSymbol: SFSymbol {
        switch self {
        case .articles:
            return .docTextImage
        case .favorites:
            return .starBubble
        case .forum:
            return .bubbleLeftAndBubbleRight
        case .bookmarks:
            return .bookmark
        case .more:
            return .squareGrid2x2Fill
        }
    }
    
    public var title: LocalizedStringResource {
        switch self {
        case .articles:
            return LocalizedStringResource("Articles", bundle: .module)
        case .favorites:
            return LocalizedStringResource("Favorites", bundle: .module)
        case .forum:
            return LocalizedStringResource("Forum", bundle: .module)
        case .bookmarks:
            return LocalizedStringResource("Bookmarks", bundle: .module)
        case .more:
            return LocalizedStringResource("More", bundle: .module)
        }
    }
}

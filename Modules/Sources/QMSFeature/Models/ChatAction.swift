//
//  ChatAction.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 29.11.2025.
//

import ExyteChat
import SFSafeSymbols
import SwiftUI

enum ChatAction: MessageMenuAction {
    case copy
    case select
    case delete
    
    func title() -> String {
        switch self {
        case .copy:
            return String(localized: "Copy", bundle: .module)
        case .select:
            return String(localized: "qms.message.select", bundle: .module)
        case .delete:
            return String(localized: "qms.message.delete", bundle: .module)
        }
    }
    
    func icon() -> Image {
        switch self {
        case .copy:
            return Image(systemSymbol: .clipboard)
        case .select:
            return Image(systemSymbol: .checkmarkCircle)
        case .delete:
            return Image(systemName: "trash")
        }
    }
}

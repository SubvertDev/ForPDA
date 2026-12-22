//
//  BBPanelType.swift
//  ForPDA
//
//  Created by Xialtal on 28.12.25.
//

import SwiftUI

public enum BBPanelType: Equatable {
    case qms
    case post(isCurator: Bool, canModerate: Bool)
    case profile
    case custom([BBPanelTag])
}

extension BBPanelType {
    var kit: [BBPanelTag] {
        switch self {
        case .qms:
            // Full forum kit: every code here is supported by BBRenderer,
            // QMS gets the same formatting options as a regular post
            // (minus curator/moderation tags, added separately for posts).
            return [
                .b, .i, .u, .s, .size, .color, .url, .listBullet, .listNumber, .quote,
                .spoiler, .spoilerWithTitle, .code, .left, .center, .right, .sub, .sup, .offtop, .hide
            ]
        case .post:
            return [
                .b, .i, .u, .s, .size, .color, .url, .listBullet, .listNumber, .quote,
                .spoiler, .spoilerWithTitle, .code, .left, .center, .right, .sub, .sup, .offtop, .hide
            ]
        case .profile:
            return [.b, .i, .u, .s, /*.url,*/ .left, .center, .right, .sub, .sup, .offtop]
        case .custom(let array):
            return array
        }
    }
}

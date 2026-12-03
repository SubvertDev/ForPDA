//
//  AvatarImage.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 03.12.2026.
//

import NukeUI
import SwiftUI

public struct AvatarImage<Placeholder: View>: View {
    
    // MARK: - Properties
    
    private let imageContainer: ImageContainer?
    private let placeholder: Placeholder

    // MARK: - Init
    
    public init(
        _ state: any LazyImageState,
        @ViewBuilder placeholder: () -> Placeholder
    ) {
        self.imageContainer = state.imageContainer
        self.placeholder = placeholder()
    }

    // MARK: - Body
    
    public var body: some View {
        if let imageContainer, let animation = AnimatedImage(container: imageContainer) {
            animation.resizable().scaledToFill()
        } else if let imageContainer {
            Image(uiImage: imageContainer.image).resizable().scaledToFill()
        } else {
            placeholder
        }
    }
}

//
//  File.swift
//  
//
//  Created by Ilia Lubianoi on 22.05.2024.
//

import SwiftUI
import UIKit
import NukeUI

public struct GifView: UIViewRepresentable {
    
    private let animation: AnimatedImageSource
    private let poster: UIImage
    
    public init?(container: ImageContainer) {
        guard let animation = container.animation else { return nil }
        self.animation = animation
        self.poster = container.image
    }

    public func makeUIView(context: Context) -> AnimatedImageView {
        let imageView = AnimatedImageView()
        imageView.playerOptions.loopCount = .infinite
        imageView.contentMode = .scaleAspectFit
        
        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        
        return imageView
    }

    public func updateUIView(_ uiView: AnimatedImageView, context: Context) {
        guard uiView.animation !== animation else { return }
        uiView.image = poster
        uiView.animation = animation
    }
}

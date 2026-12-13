//
//  TracePerformanceView+Modifier.swift
//  AnalyticsClient
//
//  Created by Ilia Lubianoi on 18.03.2025.
//

import SwiftUI
import SentrySwift

// MARK: - View

public struct TracePerformanceView<Content: View>: View {
    
    let viewName: String?
    let waitForFullDisplay: Bool?
    let content: Content
    
    public init(
        _ viewName: String? = nil,
        waitForFullDisplay: Bool? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.viewName = viewName
        self.waitForFullDisplay = waitForFullDisplay
        self.content = content()
    }
    
    public var body: some View {
        SentryTracedView(viewName, waitForFullDisplay: waitForFullDisplay) {
            content
        }
    }
}

// MARK: - Modifier

struct TracePerformanceModifier: ViewModifier {
    
    let viewName: String
    let waitForFullDisplay: Bool?

    func body(content: Content) -> some View {
        content
            .sentryTrace(viewName, waitForFullDisplay: waitForFullDisplay)
    }
}

// MARK: - Modifier Extension

public extension View {
    func tracePerformance(viewName: String, waitForFullDisplay: Bool? = nil) -> some View {
        return modifier(TracePerformanceModifier(viewName: viewName, waitForFullDisplay: waitForFullDisplay))
    }
}

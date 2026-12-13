//
//  TrackingModifier.swift
//  AnalyticsClient
//
//  Created by Ilia Lubianoi on 18.03.2025.
//

import Dependencies
import SwiftUI

// MARK: - Modifier

public enum FullDisplayReporting {
    /// The screen is ready when it first appears.
    case onAppear
    /// The feature calls reportFullyDisplayed() after loading its initial content.
    case manual
    /// Only measure initial display.
    case disabled
}

struct TrackingModifier<V: View>: ViewModifier {
    
    let viewName: String
    let fullDisplay: FullDisplayReporting
    @State private var didReportDisplay = false
    let properties: [String: Any]?
    
    init(
        for type: V.Type,
        fullDisplay: FullDisplayReporting,
        properties: [String : Any]? = nil
    ) {
        self.viewName = Self.getScreenName(from: type)
        self.properties = properties
        self.fullDisplay = fullDisplay
    }

    func body(content: Content) -> some View {
        content
            .tracePerformance(viewName: viewName, waitForFullDisplay: fullDisplay != .disabled)
            .trackAnalytics(screenName: viewName, properties: properties)
            .onAppear {
                @Dependency(\.analyticsClient) var analytics
                if fullDisplay == .onAppear && !didReportDisplay {
                    didReportDisplay = true
                    analytics.reportFullyDisplayed()
                }
                analytics.addBreadcrumb(category: "Screen", message: viewName, data: properties, type: "navigation")
            }
    }
    
    private static func getScreenName(from type: V.Type) -> String {
        var result = ""
        for char in String(describing: type) {
            if char.isUppercase && !result.isEmpty {
                result.append(" ")
            }
            result.append(char)
        }
        return result
    }
}

// MARK: - Modifier Extension

public extension View {
    /// Adds analytics & performance tracking to the view
    /// - Parameters:
    ///   - type: type of screen that it's being used on (necessary for name extraction)
    ///   - properties: analytics sent to PostHog, default is nil
    ///   - fullDisplay: When to report that the screen is ready.
    func tracking<V: View>(
        for type: V.Type,
        _ properties: [String: Any]? = nil,
        fullDisplay: FullDisplayReporting = .manual
    ) -> some View {
        return modifier(
            TrackingModifier(
                for: type,
                fullDisplay: fullDisplay,
                properties: properties
            )
        )
    }
}

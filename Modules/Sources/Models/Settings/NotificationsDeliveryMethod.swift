//
//  NotificationsDeliveryMethod.swift
//  ForPDA
//
//  Created by subvert on 23/10/2026.
//

import Foundation

public enum NotificationsDeliveryMethod: CaseIterable, Identifiable, Codable, Sendable {
    
    case push
    case background

    static var installationDefault: Self {
        #if os(iOS) && !targetEnvironment(simulator) && !DEBUG
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let profile = try? Data(contentsOf: url) {
            return installationDefault(provisioningProfile: profile)
        }
        #endif
        return .push
    }

    static func installationDefault(provisioningProfile profile: Data) -> Self {
        // The profile's CMS container can include an XML property list. Treat unknown formats as inconclusive.
        guard let start = profile.range(of: Data("<plist".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.upperBound..<profile.endIndex),
              let properties = try? PropertyListSerialization.propertyList(
                  from: profile.subdata(in: start.lowerBound..<end.upperBound),
                  format: nil
              ) as? [String: Any] else {
            return .push
        }

        // Device and enterprise profiles allow direct installation. App Store distribution profiles omit both keys.
        let devices = properties["ProvisionedDevices"] as? [String] ?? []
        let provisionsAllDevices = properties["ProvisionsAllDevices"] as? Bool ?? false
        return !devices.isEmpty || provisionsAllDevices ? .background : .push
    }
    
    public var id: String {
        description
    }
    
    var description: String {
        switch self {
        case .push:
            return "Push"
        case .background:
            return "Background"
        }
    }
}

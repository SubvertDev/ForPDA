//
//  UserClient.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 16.08.2024.
//

import Foundation
import ComposableArchitecture
import LoggerClient
import Models

// MARK: - User Session

extension SharedKey where Self == FileStorageKey<UserSession?>.Default {
    public static var userSession: Self {
        return Self[.fileStorage(.documentsDirectory.appending(component: "Session.json")), default: nil]
    }
}

// MARK: - App Settings

extension SharedReaderKey where Self == FileStorageKey<AppSettings>.Default {
    public static var appSettings: Self {
        let url = URL.documentsDirectory.appending(component: "Settings.json")
        return Self[.fileStorage(url), default: AppSettings.default]
    }
}

// MARK: - Notification Cache

public enum NotificationCacheStorage {
    public static let directory: URL = {
        if let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.subvert.forpda"
        ) {
            return container
        }

        @Dependency(\.logger[.notifications]) var logger
        logger.warning("App Group unavailable. Using the local notification cache.")

        return .documentsDirectory
    }()
}

extension SharedKey where Self == FileStorageKey<NotificationsCache>.Default {
    public static var notificationsCache: Self {
        let url = NotificationCacheStorage.directory.appending(component: "NotificationsCache.json")
        return Self[.fileStorage(url), default: NotificationsCache.default]
    }
}

// MARK: - Post Drafts Cache

extension SharedKey where Self == InMemoryKey<PostDraftsCache>.Default {
    public static var postDraftsCache: Self {
        Self[.inMemory("postDraftsCache"), default: PostDraftsCache.default]
    }
}

extension SharedKey where Self == FileStorageKey<BookmarkShelf>.Default {
    public static var bookmarkShelf: Self {
        Self[.fileStorage(.documentsDirectory.appending(component: "BookmarkShelf-v1.json")), default: BookmarkShelf()]
    }
}

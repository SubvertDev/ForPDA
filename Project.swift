import ProjectDescription

let project = Project(
    name: "ForPDA",
    settings: .projectSettings(),
    targets: [
        .target(
            name: App.name,
            destinations: .iOS,
            product: .app,
            bundleId: App.bundleId,
            deploymentTargets: App.deploymentTargets,
            infoPlist: .main,
            sources: ["Modules/App/**"],
            resources: ["Modules/Resources/**"],
            entitlements: .dictionary([
                "aps-environment": "development",
                "com.apple.security.application-groups": .array(["group.com.subvert.forpda"])
            ]),
            dependencies: [
                .Internal.AppFeature,
                .Internal.CacheClient,
                .Internal.Models,
                .target(name: "SafariExtension"),
                .target(name: "NotificationServiceExtension"),
                .SPM.TCA,
            ],
            settings: .settings(
                base: .appSettings.merging(.sharingAliasFix),
                defaultSettings: .recommended
            )
        ),
        
        // MARK: - Features
        
            .feature(
                name: "AppFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.AnnouncementFeature,
                    .Internal.APIClient,
                    .Internal.ArticleFeature,
                    .Internal.ArticlesListFeature,
                    .Internal.AuthFeature,
                    .Internal.BookmarksFeature,
                    .Internal.CacheClient,
                    .Internal.DeeplinkHandler,
                    .Internal.DeveloperFeature,
                    .Internal.DeviceSpecificationsFeature,
                    .Internal.DeviceTypeFeature,
                    .Internal.FavoritesFeature,
                    .Internal.FavoritesRootFeature,
                    .Internal.ForumEventLogFeature,
                    .Internal.ForumFeature,
                    .Internal.ForumsListFeature,
                    .Internal.HapticClient,
                    .Internal.HistoryFeature,
                    .Internal.LoggerClient,
                    .Internal.LogStoreFeature,
                    .Internal.MentionsFeature,
                    .Internal.Models,
                    .Internal.MoreFeature,
                    .Internal.NotificationsClient,
                    .Internal.NotificationsFeature,
                    .Internal.PageNavigationFeature,
                    .Internal.PersistenceKeys,
                    .Internal.ProfileFeature,
                    .Internal.QMSFeature,
                    .Internal.QMSListFeature,
                    .Internal.ReputationChangeFeature,
                    .Internal.ReputationFeature,
                    .Internal.SearchFeature,
                    .Internal.SearchResultFeature,
                    .Internal.SettingsFeature,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.TicketFeature,
                    .Internal.TicketsListFeature,
                    .Internal.ToastClient,
                    .Internal.TopicFeature,
                    .SPM.AlertToast,
                    .SPM.TCA,
                    .SPM.SFSafeSymbols
                ]
            ),
        
            .feature(
                name: "AnnouncementFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.PageNavigationFeature,
                    .Internal.ParsingClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .Internal.TopicBuilder,
                    .SPM.NukeUI,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "ArticleFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.AuthFeature,
                    .Internal.CacheClient,
                    .Internal.GalleryFeature,
                    .Internal.HapticClient,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.ParsingClient,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.ReputationChangeFeature,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.ToastClient,
                    .Internal.FormFeature,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI,
                    .SPM.SmoothGradient,
                    .SPM.TCA,
                    .SPM.YouTubePlayerKit
                ]
            ),
        
            .feature(
                name: "ArticlesListFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.CacheClient,
                    .Internal.HapticClient,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.ToastClient,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "AuthFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.HapticClient,
                    .Internal.PersistenceKeys,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
            
            .feature(
                name: "BBPanelFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.SharedUI,
                    .Internal.UploadBoxFeature,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
             ),
        
            .feature(
                name: "BookmarksFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "CreateChatFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.QMSClient,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "DeeplinkHandler",
                hasResources: false,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "DeveloperFeature",
                hasResources: false,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TopicBuilder,
                    .SPM.TCA
                ]
            ),
            
            .feature(
                name: "DeviceSpecificationsFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.GalleryFeature,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .SPM.NukeUI,
                    .SPM.TCA,
                ]
            ),
            
            .feature(
                name: "DeviceTypeFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "FavoritesFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PageNavigationFeature,
                    .Internal.PasteboardClient,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.ToastClient,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "FavoritesRootFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.BookmarksFeature,
                    .Internal.FavoritesFeature,
                    .Internal.Models,
                    .Internal.PageNavigationFeature,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),

            .feature(
                name: "ForumEventLogFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.BBBuilder,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "ForumFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.BBBuilder,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PageNavigationFeature,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.ToastClient,
                    .Internal.TopicEditFeature,
                    .Internal.FormFeature,
                    .Internal.ForumMergeFeature,
                    .Internal.ForumMoveFeature,
                    .Internal.ForumStatFeature,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "ForumsListFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),

            .feature(
                name: "ForumMergeFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .SPM.TCA,
                ]
            ),

            .feature(
                name: "ForumMoveFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.DeeplinkHandler,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .SPM.TCA,
                ]
            ),
            
            .feature(
                name: "ForumStatFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
             ),
        
            .feature(
                name: "GalleryFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.Nuke,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "HistoryFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.PageNavigationFeature,
                    .Internal.SharedUI,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),

            .feature(
                name: "LogStoreFeature",
                hasResources: false,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "MentionsFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PageNavigationFeature,
                    .Internal.SharedUI,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "MoreFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.AuthFeature,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "NotificationsFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "ProfileFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.BBBuilder,
                    .Internal.BBPanelFeature,
                    .Internal.CacheClient,
                    .Internal.CreateChatFeature,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.ParsingClient,
                    .Internal.PersistenceKeys,
                    .Internal.ReputationChangeFeature,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .Internal.TopicBuilder,
                    .Internal.FormFeature,
                    .Internal.UserPunishmentFeature,
                    .SPM.NukeUI,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "PageNavigationFeature",
                dependencies: [
                    .Internal.Models,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
             ),
        
            .feature(
                name: "QMSListFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CreateChatFeature,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.QMSClient,
                    .Internal.SharedUI,
                    .SPM.NukeUI,
                    .SPM.SkeletonUI,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "QMSFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.AnalyticsClient,
                    .Internal.BBBuilder,
                    .Internal.BBPanelFeature,
                    .Internal.GalleryFeature,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PersistenceKeys,
                    .Internal.QMSClient,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.TopicBuilder,
                    .Internal.UploadBoxFeature,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "ReputationChangeFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .Internal.TCAExtensions,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
             ),
        
            .feature(
                name: "ReputationFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.FormFeature,
                    .Internal.ToastClient,
                    .Internal.UserPunishmentFeature,
                    .SPM.TCA,
                ]
             ),
        
            .feature(
                name: "SearchFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.TCA,
                ]
            ),
            
            .feature(
                name: "SearchResultFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.BBBuilder,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PageNavigationFeature,
                    .Internal.PersistenceKeys,
                    .Internal.PasteboardClient,
                    .Internal.SharedUI,
                    .Internal.ToastClient,
                    .Internal.TopicBuilder,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "SettingsFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.QMSClient,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),

            .feature(
                name: "TicketFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TicketClient,
                    .Internal.TicketStatusHistoryFeature,
                    .Internal.ToastClient,
                    .Internal.TopicBuilder,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),

            .feature(
                name: "TicketsListFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.PageNavigationFeature,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.SharedUI,
                    .Internal.TicketClient,
                    .Internal.TicketStatusHistoryFeature,
                    .Internal.ToastClient,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),

            .feature(
                name: "TicketStatusHistoryFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.TicketClient,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "TopicBuilder",
                dependencies: [
                    .Internal.BBBuilder,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.NukeUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
            
            .feature(
                name: "TopicEditFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "TopicFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.CacheClient,
                    .Internal.DeeplinkHandler,
                    .Internal.GalleryFeature,
                    .Internal.Models,
                    .Internal.NotificationsClient,
                    .Internal.PageNavigationFeature,
                    .Internal.ParsingClient,
                    .Internal.PasteboardClient,
                    .Internal.PersistenceKeys,
                    .Internal.ReputationChangeFeature,
                    .Internal.SharedUI,
                    .Internal.TCAExtensions,
                    .Internal.ToastClient,
                    .Internal.TopicBuilder,
                    .Internal.TopicEditFeature,
                    .Internal.FormFeature,
                    .Internal.ForumMoveFeature,
                    .Internal.ForumStatFeature,
                    .Internal.UserPunishmentFeature,
                    .SPM.MemberwiseInit,
                    .SPM.NukeUI,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
            
            .feature(
                name: "UploadBoxFeature",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.SharedUI,
                    .SPM.TCA,
                ]
            ),

            .feature(
                name: "UserPunishmentFeature",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.SFSafeSymbols,
                    .SPM.TCA,
                ]
            ),
        
            .feature(
                name: "FormFeature",
                hasTests: true,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.APIClient,
                    .Internal.BBPanelFeature,
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .Internal.TopicBuilder,
                    .Internal.UploadBoxFeature,
                    .SPM.NukeUI,
                    .SPM.RichTextKit,
                    .SPM.TCA,
                ]
            ),
        
        // MARK: - Clients -
        
            .feature(
                name: "APIClient",
                hasResources: false,
                dependencies: [
                    .Internal.CacheClient,
                    .Internal.Models,
                    .Internal.ParsingClient,
                    .Internal.PersistenceKeys,
                    .SPM.PDAPI,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "AnalyticsClient",
                hasResources: false,
                dependencies: [
                    .Internal.LoggerClient,
                    .Internal.Models,
                    .Internal.PersistenceKeys,
                    .SPM.PostHog,
                    .SPM.Sentry,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "ParsingClient",
                hasResources: false,
                dependencies: [
                    .Internal.Models,
                    .SPM.TCA,
                    .SPM.ZMarkupParser,
                ]
            ),

            .feature(
                name: "TicketClient",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.ParsingClient,
                    .SPM.PDAPI,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "ToastClient",
                dependencies: [
                    .Internal.HapticClient,
                    .Internal.Models,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "PasteboardClient",
                hasResources: false,
                dependencies: [
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "NotificationsClient",
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.CacheClient,
                    .Internal.LoggerClient,
                    .Internal.Models,
                    .Internal.ParsingClient,
                    .Internal.PersistenceKeys,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "QMSClient",
                dependencies: [
                    .Internal.APIClient,
                    .Internal.Models,
                    .Internal.ParsingClient,
                    .Internal.NotificationsClient,
                    .Internal.PersistenceKeys,
                    .SPM.PDAPI,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "HapticClient",
                hasResources: false,
                dependencies: [
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "CacheClient",
                hasResources: false,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.Models,
                    .SPM.Cache,
                    .SPM.Nuke,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "LoggerClient",
                hasResources: false,
                dependencies: [
                    .SPM.TCA
                ]
            ),
        
        // MARK: - Shared -
        
            .feature(
                name: "Models",
                dependencies: [
                    .SPM.SFSafeSymbols
                ]
            ),
        
            .feature(
                name: "SharedUI",
                dependencies: [
                    .Internal.Models,
                    .SPM.NukeUI,
                    .SPM.RichTextKit,
                    .SPM.SFSafeSymbols,
                    .SPM.SkeletonUI
                ]
            ),
        
            .feature(
                name: "TCAExtensions",
                dependencies: [
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "PersistenceKeys",
                hasResources: false,
                dependencies: [
                    .Internal.LoggerClient,
                    .Internal.Models,
                    .SPM.TCA
                ]
            ),
        
            .feature(
                name: "BBBuilder",
                hasTests: true,
                dependencies: [
                    .Internal.AnalyticsClient,
                    .Internal.LoggerClient,
                    .Internal.Models,
                    .Internal.SharedUI,
                    .SPM.TCA
                ]
            ),
        
        // MARK: - Tests -

            .target(
                name: "AnalyticsClientTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".AnalyticsClient.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/AnalyticsClientTests/**"],
                dependencies: [.Internal.AnalyticsClient, .Internal.APIClient],
                settings: .settings(base: .targetSettings, defaultSettings: .recommended)
            ),

            .target(
                name: "DeeplinkHandlerTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".DeeplinkHandler.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/DeeplinkHandlerTests/**"],
                dependencies: [.Internal.DeeplinkHandler],
                settings: .settings(base: .targetSettings.merging(.sharingAliasFix), defaultSettings: .recommended)
            ),

            .target(
                name: "NotificationsClientTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".NotificationsClient.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/NotificationsClientTests/**"],
                dependencies: [
                    .Internal.NotificationsClient,
                    .SPM.CustomDump,
                ],
                settings: .settings(
                    base: .targetSettings,
                    defaultSettings: .recommended
                )
            ),

            .target(
                name: "ParsingClientTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".ParsingClient.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/ParsingClientTests/**"],
                dependencies: [
                    .Internal.Models,
                    .Internal.ParsingClient,
                    .SPM.CustomDump,
                ],
                settings: .settings(
                    base: .targetSettings,
                    defaultSettings: .recommended
                )
            ),
        
            .target(
                name: "QMSClientTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".QMSClient.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/QMSClientTests/**"],
                dependencies: [
                    .Internal.Models,
                    .Internal.QMSClient,
                    .SPM.TCA,
                ],
                settings: .settings(
                    base: .targetSettings.merging(.sharingAliasFix),
                    defaultSettings: .recommended
                )
            ),
        
            .target(
                name: "QMSFeatureTests",
                destinations: App.destinations,
                product: .unitTests,
                bundleId: App.bundleId + ".QMSFeature.Tests",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .default,
                sources: ["Modules/Tests/QMSFeatureTests/**"],
                dependencies: [
                    .Internal.Models,
                    .Internal.QMSFeature,
                    .Internal.SharedUI,
                    .SPM.TCA,
                ],
                settings: .settings(
                    base: .targetSettings.merging(.sharingAliasFix),
                    defaultSettings: .recommended
                )
            ),
        
//            .target(
//                name: "ForPDATests",
//                destinations: .iOS,
//                product: .unitTests,
//                bundleId: "com.subvert.forpda.tests",
//                deploymentTargets: App.deploymentTargets,
//                infoPlist: .default,
//                sources: ["Modules/Tests/ForPDATests/**"],
//                resources: [],
//                dependencies: [
//                    .target(name: "ForPDA"),
//                    .Internal.ArticlesListFeature,
//                    .Internal.BBBuilder,
//                    .Internal.Models,
//                    .Internal.SharedUI,
//                    .SPM.TCA
//                ]
//            ),
        
        .tests(
            name: "BBBuilder",
            dependencies: [
                .Internal.BBBuilder,
                .Internal.Models,
                .Internal.SharedUI
            ]
        ),
        
        .tests(
            name: "FormFeature",
            dependencies: [
                .Internal.APIClient,
                .Internal.Models,
                .Internal.FormFeature,
                .SPM.TCA
            ]
        ),
        
        // MARK: - Extensions -
        
            .target(
                name: "SafariExtension",
                destinations: .iOS,
                product: .appExtension,
                bundleId: App.bundleId + "." + "safariextension",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .safariExtension,
                sources: ["Extensions/Safari/**"],
                resources: [
                    .glob(
                        pattern: "Extensions/Safari/Resources/**",
                        excluding: [
                            "Extensions/Safari/Resources/_locales/**",
                            "Extensions/Safari/Resources/images/**"
                        ]
                    ),
                    .folderReference(path: "Extensions/Safari/Resources/_locales"),
                    .folderReference(path: "Extensions/Safari/Resources/images")
                ],
                settings: .settings(
                    base: SettingsDictionary()
                        .manualCodeSigning(
                            identity: "iPhone Developer",
                            provisioningProfileSpecifier: "match Development com.subvert.forpda.safariextension"
                        )
                        .setDevelopmentTeam("7353CQCGQC")
                        .merging([
                            "TARGETED_DEVICE_FAMILY": "1",
                            "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO"
                        ])
                )
            ),

            .target(
                name: "NotificationServiceExtension",
                destinations: .iOS,
                product: .appExtension,
                bundleId: App.bundleId + "." + "nse",
                deploymentTargets: App.deploymentTargets,
                infoPlist: .notificationServiceExtension,
                sources: ["Extensions/NotificationService/**"],
                resources: ["Extensions/NotificationService/Resources/**"],
                entitlements: .dictionary([
                    "com.apple.security.application-groups": .array(["group.com.subvert.forpda"])
                ]),
                dependencies: [
                    .Internal.Models,
                    .Internal.NotificationsClient,
                ],
                settings: .settings(
                    base: SettingsDictionary()
                        .manualCodeSigning(
                            identity: "iPhone Developer",
                            provisioningProfileSpecifier: "match Development com.subvert.forpda.nse"
                        )
                        .setDevelopmentTeam("7353CQCGQC")
                        .merging([
                            "TARGETED_DEVICE_FAMILY": "1",
                            "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO"
                        ])
                )
            )
    ],
    resourceSynthesizers: [
        .plists(),
        .fonts(),
        .custom(name: "UI", parser: .assets, extensions: ["xcassets"])
    ]
)

// MARK: - Helpers

struct App {
    static let name = "ForPDA"
    static let destinations: Destinations = .iOS
    static let bundleId = "com.subvert.forpda"
    static let deploymentTargets: DeploymentTargets = .iOS("16.0")
}

extension ProjectDescription.Target {
    
    static func feature(
        name: String,
        productType: Product = defaultProductType(),
        hasTests: Bool = false,
        hasResources: Bool = true,
        dependencies: [TargetDependency]
    ) -> ProjectDescription.Target {
        
        var resources: [ResourceFileElement] = []
        if hasResources {
            resources.append("Modules/Sources/\(name)/Resources/**")
        }
        
        var infoPlist: InfoPlist = .default
        if name == "SharedUI" {
            infoPlist = .extendingDefault(with: ["UIAppFonts": "fontello.ttf"])
        }
        
        let sources: SourceFilesList
        if hasTests {
            sources = [.glob("Modules/Sources/\(name)/Sources/**")]
        } else {
            sources = [.glob("Modules/Sources/\(name)/**")]
        }
        
        let baseSettings: SettingsDictionary = .targetSettings
            .merging(dependencies.contains(.SPM.TCA) ? .sharingAliasFix : [:])
        
        return .target(
            name: name,
            destinations: App.destinations,
            product: productType,
            bundleId: App.bundleId + "." + name,
            deploymentTargets: App.deploymentTargets,
            infoPlist: infoPlist,
            sources: sources,
            resources: .resources(resources),
            dependencies: dependencies,
            settings: .settings(
                base: baseSettings,
                defaultSettings: .recommended
            )
        )
    }
    
    static func tests(
        name: String,
        dependencies: [TargetDependency]
    ) -> ProjectDescription.Target {
        let baseSettings: SettingsDictionary = .targetSettings
            .merging(dependencies.contains(.SPM.TCA) ? .sharingAliasFix : [:])
                
        return .target(
            name: name + "Tests",
            destinations: App.destinations,
            product: .unitTests,
            bundleId: App.bundleId + "." + name + ".Tests",
            deploymentTargets: App.deploymentTargets,
            infoPlist: .default,
            sources: ["Modules/Sources/\(name)/Tests/**"],
            // resources: ["Modules/Resources/**"],
            dependencies: dependencies,
            settings: .settings(
                base: baseSettings,
                defaultSettings: .recommended
            )
        )
    }
    
    static func defaultProductType() -> ProjectDescription.Product {
        if case let .string(linking) = Environment.linking {
            return linking == "static" ? .staticFramework : .framework
        } else {
            return .framework
        }
    }
}

// MARK: - Settings Extension

extension Settings {
    
    static func projectSettings() -> ProjectDescription.Settings {
        return .settings(
            base: SettingsDictionary()
                .swiftVersion("6.0")
                .otherSwiftFlags(.longTypeCheckingFlags)
                .enableL10nGeneration(),
            configurations: [
                .debug(name: "Debug", xcconfig: "Configs/App.xcconfig"),
                .release(name: "Release", settings: .init().enableDsym(), xcconfig: "Configs/App.xcconfig"),
            ]
        )
    }
}

extension SettingsDictionary {
    static let appSettings = SettingsDictionary()
        .merging(.targetSettings)
        .setAppName(App.name)
        .setDevelopmentTeam("7353CQCGQC")
    
        .includeAppIcon()
        .merging(["CODE_SIGNING_ALLOWED": .string("YES")])
        .manualCodeSigning(
            identity: "Apple Development",
            provisioningProfileSpecifier: "match Development com.subvert.forpda"
        )
    
    static let targetSettings = SettingsDictionary()
        .useIPhoneAsSingleDestination()
        .disableAssetGeneration()
        .excludeAppIcon()
        .disableCodeSigning()
    
    public static let sharingSpmFix = SettingsDictionary()
        .merging(["PRODUCT_NAME": "PFSharing"])
        .merging(.sharingAliasFix)
    
    static let sharingAliasFix = SettingsDictionary()
        .otherSwiftFlags(["-module-alias", "Sharing=PFSharing"])
}

extension Dictionary where Key == String, Value == SettingValue {
    func setAppName(_ name: String) -> SettingsDictionary {
        return merging(["INFOPLIST_KEY_CFBundleDisplayName": .string(name)])
    }
    
    func setDevelopmentTeam(_ teamId: String) -> SettingsDictionary {
        return merging(["DEVELOPMENT_TEAM[sdk=iphoneos*]": .string(teamId)])
    }
    
    func disableAssetGeneration() -> SettingsDictionary {
        return merging(["ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS": .string("NO")])
    }
    
    func includeAppIcon() -> SettingsDictionary {
        return merging(["ASSETCATALOG_COMPILER_APPICON_NAME": .string("AppIcon-$(RELEASE_CHANNEL)")])
    }
    
    func excludeAppIcon() -> SettingsDictionary {
        return merging(["ASSETCATALOG_COMPILER_APPICON_NAME": .string("")])
    }
    
    func disableCodeSigning() -> SettingsDictionary {
        return merging(["CODE_SIGNING_ALLOWED": .string("NO")])
            .manualCodeSigning(identity: nil, provisioningProfileSpecifier: nil)
    }
    
    func useIPhoneAsSingleDestination() -> SettingsDictionary {
        return merging([
            "TARGETED_DEVICE_FAMILY": "1",
            "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO"
        ])
    }
    
    func enableL10nGeneration() -> SettingsDictionary {
        return merging([
            "SWIFT_EMIT_LOC_STRINGS": "YES",
            "LOCALIZATION_EXPORT_SUPPORTED": "YES",
            "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES"
        ])
    }
    
    func enableDsym() -> SettingsDictionary {
        return merging(["DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym"])
    }
}

extension Array where Element == String {
    static let longTypeCheckingFlags = [
        "-Xfrontend",
        "-warn-long-function-bodies=700",
        "-Xfrontend",
        "-warn-long-expression-type-checking=150"
    ]
}

// MARK: - InfoPlist extension

extension InfoPlist {
    static let main = InfoPlist.extendingDefault(
        with: [
            "ITSAppUsesNonExemptEncryption": "NO",
            
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)", 
            "CFBundleLocalizations": ["en", "ru"],
            "CFBundleURLTypes": [
                [
                    "CFBundleTypeRole": "Editor",
                    "CFBundleURLName": "com.subvert.forpda",
                    "CFBundleURLSchemes": ["forpda"]
                ]
            ],
            
            "UILaunchStoryboardName": "LaunchScreen",
            "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
            "UIBackgroundModes": ["fetch"],
            
            "BGTaskSchedulerPermittedIdentifiers": ["com.subvert.forpda.background.notifications"],
            
            "NSCameraUsageDescription": "To capture and send photos in QMS",
            "NSMicrophoneUsageDescription": "To send voice messages in QMS",
            "NSPhotoLibraryUsageDescription": "To send attachments in QMS",
            
            "POSTHOG_TOKEN": "$(POSTHOG_TOKEN)",
            "SENTRY_DSN": "$(SENTRY_DSN)",
            "RELEASE_CHANNEL": "$(RELEASE_CHANNEL)"
        ]
    )
    
    static let safariExtension = InfoPlist.extendingDefault(
        with: [
            "CFBundleDisplayName": "$(PRODUCT_NAME)",
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
            "NSExtension": [
                "NSExtensionPointIdentifier": "com.apple.Safari.web-extension",
                "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).SafarWebExtensionHandler"
            ]
        ]
    )

    static let notificationServiceExtension = InfoPlist.extendingDefault(
        with: [
            "CFBundleDisplayName": "$(PRODUCT_NAME)",
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
            "NSExtension": [
                "NSExtensionPointIdentifier": "com.apple.usernotifications.service",
                "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).NotificationService"
            ]
        ]
    )
}

// MARK: - Dependencies

extension TargetDependency {
    struct Internal {}
}

extension TargetDependency.Internal {
    // Features
    static let AnnouncementFeature =    TargetDependency.target(name: "AnnouncementFeature")
    static let AppFeature =             TargetDependency.target(name: "AppFeature")
    static let ArticleFeature =         TargetDependency.target(name: "ArticleFeature")
    static let ArticlesListFeature =    TargetDependency.target(name: "ArticlesListFeature")
    static let AuthFeature =            TargetDependency.target(name: "AuthFeature")
    static let BBPanelFeature =         TargetDependency.target(name: "BBPanelFeature")
    static let BookmarksFeature =       TargetDependency.target(name: "BookmarksFeature")
    static let CreateChatFeature =      TargetDependency.target(name: "CreateChatFeature")
    static let DeeplinkHandler =        TargetDependency.target(name: "DeeplinkHandler")
    static let DeveloperFeature =       TargetDependency.target(name: "DeveloperFeature")
    static let DeviceSpecificationsFeature = TargetDependency.target(name: "DeviceSpecificationsFeature")
    static let DeviceTypeFeature =      TargetDependency.target(name: "DeviceTypeFeature")
    static let FavoritesFeature =       TargetDependency.target(name: "FavoritesFeature")
    static let FavoritesRootFeature =   TargetDependency.target(name: "FavoritesRootFeature")
    static let FormFeature =            TargetDependency.target(name: "FormFeature")
    static let ForumEventLogFeature =   TargetDependency.target(name: "ForumEventLogFeature")
    static let ForumFeature =           TargetDependency.target(name: "ForumFeature")
    static let ForumsListFeature =      TargetDependency.target(name: "ForumsListFeature")
    static let ForumMergeFeature =      TargetDependency.target(name: "ForumMergeFeature")
    static let ForumMoveFeature =       TargetDependency.target(name: "ForumMoveFeature")
    static let ForumStatFeature =       TargetDependency.target(name: "ForumStatFeature")
    static let GalleryFeature =         TargetDependency.target(name: "GalleryFeature")
    static let HistoryFeature =         TargetDependency.target(name: "HistoryFeature")
    static let LogStoreFeature =        TargetDependency.target(name: "LogStoreFeature")
    static let MentionsFeature =        TargetDependency.target(name: "MentionsFeature")
    static let MoreFeature =            TargetDependency.target(name: "MoreFeature")
    static let NotificationsFeature =   TargetDependency.target(name: "NotificationsFeature")
    static let PageNavigationFeature =  TargetDependency.target(name: "PageNavigationFeature")
    static let ProfileFeature =         TargetDependency.target(name: "ProfileFeature")
    static let QMSFeature =             TargetDependency.target(name: "QMSFeature")
    static let QMSListFeature =         TargetDependency.target(name: "QMSListFeature")
    static let ReputationChangeFeature = TargetDependency.target(name: "ReputationChangeFeature")
    static let ReputationFeature =      TargetDependency.target(name: "ReputationFeature")
    static let SearchFeature =          TargetDependency.target(name: "SearchFeature")
    static let SearchResultFeature =    TargetDependency.target(name: "SearchResultFeature")
    static let SettingsFeature =        TargetDependency.target(name: "SettingsFeature")
    static let TicketFeature =          TargetDependency.target(name: "TicketFeature")
    static let TicketsListFeature =     TargetDependency.target(name: "TicketsListFeature")
    static let TicketStatusHistoryFeature = TargetDependency.target(name: "TicketStatusHistoryFeature")
    static let TopicBuilder =           TargetDependency.target(name: "TopicBuilder")
    static let TopicEditFeature =       TargetDependency.target(name: "TopicEditFeature")
    static let TopicFeature =           TargetDependency.target(name: "TopicFeature")
    static let UploadBoxFeature =       TargetDependency.target(name: "UploadBoxFeature")
    static let UserPunishmentFeature =  TargetDependency.target(name: "UserPunishmentFeature")
    
    // Clients
    static let AnalyticsClient =     TargetDependency.target(name: "AnalyticsClient")
    static let APIClient =           TargetDependency.target(name: "APIClient")
    static let CacheClient =         TargetDependency.target(name: "CacheClient")
    static let HapticClient =        TargetDependency.target(name: "HapticClient")
    static let LoggerClient =        TargetDependency.target(name: "LoggerClient")
    static let NotificationsClient = TargetDependency.target(name: "NotificationsClient")
    static let ParsingClient =       TargetDependency.target(name: "ParsingClient")
    static let PasteboardClient =    TargetDependency.target(name: "PasteboardClient")
    static let QMSClient =           TargetDependency.target(name: "QMSClient")
    static let TicketClient =        TargetDependency.target(name: "TicketClient")
    static let ToastClient =         TargetDependency.target(name: "ToastClient")
    
    // Shared
    static let BBBuilder =           TargetDependency.target(name: "BBBuilder")
    static let Models =              TargetDependency.target(name: "Models")
    static let PersistenceKeys =     TargetDependency.target(name: "PersistenceKeys")
    static let SharedUI =            TargetDependency.target(name: "SharedUI")
    static let TCAExtensions =       TargetDependency.target(name: "TCAExtensions")
}

extension TargetDependency {
    struct SPM {}
}

extension TargetDependency.SPM {
    static let AlertToast =     TargetDependency.external(name: "AlertToast")
    static let Cache =          TargetDependency.external(name: "Cache")
    static let CustomDump =     TargetDependency.external(name: "CustomDump")
    static let MemberwiseInit = TargetDependency.external(name: "MemberwiseInit")
    static let Nuke =           TargetDependency.external(name: "Nuke")
    static let NukeUI =         TargetDependency.external(name: "NukeUI")
    static let PDAPI =          TargetDependency.external(name: "PDAPI_SPM")
    static let PostHog =        TargetDependency.external(name: "PostHog")
    static let RichTextKit =    TargetDependency.external(name: "RichTextKit")
    static let Sentry =         TargetDependency.external(name: "SentrySPM")
    static let SFSafeSymbols =  TargetDependency.external(name: "SFSafeSymbols")
    static let SkeletonUI =     TargetDependency.external(name: "SkeletonUI")
    static let SmoothGradient = TargetDependency.external(name: "SmoothGradient")
    static let TCA =            TargetDependency.external(name: "ComposableArchitecture")
    static let YouTubePlayerKit = TargetDependency.external(name: "YouTubePlayerKit")
    static let ZMarkupParser =  TargetDependency.external(name: "ZMarkupParser")
}

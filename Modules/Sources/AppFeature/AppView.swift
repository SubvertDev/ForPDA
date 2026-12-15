//
//  File.swift
//  
//
//  Created by Ilia Lubianoi on 09.04.2024.
//

import AlertToast
import AnnouncementFeature
import APIClient
import ArticleFeature
import ArticlesListFeature
import AuthFeature
import BookmarksFeature
import ComposableArchitecture
import DeveloperFeature
import FavoritesFeature
import FavoritesRootFeature
import ForumFeature
import ForumsListFeature
import HistoryFeature
import MentionsFeature
import Models
import NotificationsFeature
import LogStoreFeature
import PageNavigationFeature
import ProfileFeature
import QMSFeature
import QMSListFeature
import SettingsFeature
import SFSafeSymbols
import SharedUI
import SwiftUI
import AnalyticsClient
import ToastClient
import TopicFeature

public struct AppView: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<AppFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.colorScheme) private var systemColorScheme
    
    let pageStore = StoreOf<PageNavigationFeature>.init(
        initialState: PageNavigationFeature.State(type: .topic),
        reducer: { PageNavigationFeature() }
    )
    
    // MARK: - Init
    
    public init(store: StoreOf<AppFeature>) {
        self.store = store
        
        let tabBarAppearance: UITabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithTransparentBackground()
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }
    
    // MARK: - Body
        
    public var body: some View {
        WithPerceptionTracking {
            ZStack(alignment: .bottom) {
                if #available(iOS 26.0, *) {
                    LiquidTabView(store: store)
                } else {
                    OldTabView(store: store)
                }
                
                ToastView(toast: store.toastMessage)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                
            }
            .overlay(alignment: .top) {
                #if DEBUG
                if store.showConnectionState {
                    let text = store.connectionState?.description ?? "unknown"
                    let color = store.connectionState?.color ?? .gray
                    Text(text)
                        .padding(4)
                        .background(color, in: RoundedRectangle(cornerRadius: 8))
                        .offset(y: -12)
                }
                #endif
            }
            .animation(.default, value: store.toastMessage)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .preferredColorScheme(store.appSettings.appColorScheme.asColorScheme)
            .sheet(item: $store.scope(\.$logStore, action: \.logStore)) { store in
                NavigationStack {
                    LogStoreScreen(store: store)
                        .tracking(for: LogStoreScreen.self)
                }
            }
            .alert($store.scope(\.$alert, action: \.alert))
            // Tint and environment should be after sheets/covers
            .tint(store.appSettings.appTintColor.asColor)
            .environment(\.tintColor, store.appSettings.appTintColor.asColor)
            .environment(
                \.backgroundColors,
                .resolve(
                    theme: store.appSettings.backgroundTheme,
                    appColorScheme: store.appSettings.appColorScheme,
                    systemColorScheme: systemColorScheme
                )
            )
            .onAppear {
                withAnimation {
                    _ = store.send(.onAppear)
                }
            }
            .onShake {
                store.send(.onShake)
            }
        }
    }
}

// MARK: - Liquid Tab View

@available(iOS 26.0, *)
struct LiquidTabView: View {
    
    @SwiftUI.Bindable var store: StoreOf<AppFeature>
    
    // Fix for iOS 26.4 broken availability check, revisit later
    var selectionBinding: Binding<AppTab> {
        Binding(
            get: {
                _PerceptionLocals.$skipPerceptionChecking.withValue(true) { store.selectedTab }
            },
            set: {
                store.send(.didSelectTab($0))
            }
        )
    }
    
    var body: some View {
        _PerceptionLocals.$skipPerceptionChecking.withValue(true) {
            TabView(selection: selectionBinding) {
                Tab(
                    AppTab.articles.title,
                    systemSymbol: AppTab.articles.iconSymbol,
                    value: .articles
                ) {
                    StackTabView(store: store.scope(\.articlesTab, action: \.articlesTab))
                }
                
                Tab(
                    AppTab.favorites.title,
                    systemSymbol: AppTab.favorites.iconSymbol,
                    value: .favorites
                ) {
                    StackTabView(store: store.scope(\.favoritesTab, action: \.favoritesTab))
                }
                .badge(store.favoritesBadges)
                
                Tab(
                    AppTab.bookmarks.title,
                    systemSymbol: AppTab.bookmarks.iconSymbol,
                    value: .bookmarks
                ) {
                    StackTabView(store: store.scope(\.bookmarksTab, action: \.bookmarksTab))
                }
                
                Tab(
                    AppTab.forum.title,
                    systemSymbol: AppTab.forum.iconSymbol,
                    value: .forum
                ) {
                    StackTabView(store: store.scope(\.forumTab, action: \.forumTab))
                }
                
                Tab(
                    AppTab.more.title,
                    systemSymbol: AppTab.more.iconSymbol,
                    value: .more
                ) {
                    StackTabView(store: store.scope(\.moreTab, action: \.moreTab))
                }
                .badge(store.profileBadges)
            }
            .tabBarMinimizeBehavior(store.appSettings.hideTabBarOnScroll ? .onScrollDown : .never)
            .if(store.appSettings.experimentalFloatingNavigation) { content in
                if #available(iOS 26.1, *) {
                    let isEnabled = getNavigation()?.state.totalPages ?? 0 > 1
                    content
                        .tabViewBottomAccessory(isEnabled: isEnabled) {
                            if let navigationStore = getNavigation() {
                                PageNavigation(store: navigationStore)
                            }
                        }
                } else {
                    content
                        .tabViewBottomAccessory {
                            if let navigationStore = getNavigation() {
                                PageNavigation(store: navigationStore)
                            }
                        }
                }
            }
        }
    }
}

// MARK: - Old Tab View

@available(iOS, deprecated: 26.0, message: "Use LiquidTabView instead")
struct OldTabView: View {
    
    @Perception.Bindable var store: StoreOf<AppFeature>
    @State private var shouldAnimatedTabItem: [Bool] = Array(repeating: false, count: AppTab.allCases.count)
    @Environment(\.backgroundColors) private var backgroundColors

    var body: some View {
        WithPerceptionTracking {
            TabView(selection: $store.selectedTab) {
                StackTabView(store: store.scope(\.articlesTab, action: \.articlesTab))
                    .tag(AppTab.articles)
                
                StackTabView(store: store.scope(\.favoritesTab, action: \.favoritesTab))
                    .tag(AppTab.favorites)
                
                StackTabView(store: store.scope(\.bookmarksTab, action: \.bookmarksTab))
                    .tag(AppTab.bookmarks)
                
                StackTabView(store: store.scope(\.forumTab, action: \.forumTab))
                    .tag(AppTab.forum)
                
                StackTabView(store: store.scope(\.moreTab, action: \.moreTab))
                    .tag(AppTab.more)
            }
            
            Group {
                if store.showTabBar {
                    PDATabView()
                        .transition(.move(edge: .bottom))
                }
            }
            // Animation on whole ZStack breaks safeareainset for next screens
            .animation(.default, value: store.showTabBar)
        }
    }
    
    // MARK: - PDA Tab Item
    
    @ViewBuilder
    private func PDATabItem(title: LocalizedStringResource, iconSymbol: SFSymbol, index: Int) -> some View {
        VStack(spacing: 0) {
            Image(systemSymbol: iconSymbol)
                .font(.body)
                .bounceUpByLayerEffect(value: shouldAnimatedTabItem[index])
                .frame(width: 32, height: 32)
            
            Text(title)
                .font(.caption2)
        }
        .foregroundStyle(store.selectedTab.rawValue == index
                         ? store.appSettings.appTintColor.asColor
                         : Color(.Labels.quaternary))
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - PDA Tab View
    
    @ViewBuilder
    private func PDATabView() -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    WithPerceptionTracking {
                        Button {
                            store.send(.didSelectTab(tab))
                            shouldAnimatedTabItem[tab.rawValue].toggle()
                        } label: {
                            PDATabItem(title: tab.title, iconSymbol: tab.iconSymbol, index: tab.rawValue)
                                .padding(.top, 2.5)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: 84)
        .background(backgroundColors.primary)
        .clipShape(.rect(topLeadingRadius: 16, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 16))
        .shadow(color: Color(.Labels.primary).opacity(0.15), radius: 2)
        .offset(y: 34) // TODO: Check for different screens
    }
}

// MARK: - Toast View

struct ToastView: View {
    
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    @State private var isPresented = false
    @State private var isExpanded = true
    @State private var duration = 5
    @State private var pendingTask: Task<Void, Never>?
    @State private var lastToast: ToastMessage!
    
    let toast: ToastMessage?

    var body: some View {
        ZStack {
            if isPresented, let toast = lastToast {
                HStack(spacing: 0) {
                    Image(systemSymbol: toast.isError ? .xmarkCircleFill : .checkmarkCircleFill)
                        .font(.body)
                        .foregroundStyle(toast.isError ? Color(.Main.red) : tintColor)
                        .frame(width: 32, height: 32)
                    
                    if isExpanded {
                        Text(toast.text)
                            .font(.caption)
                            .foregroundStyle(Color(.Labels.primary))
                            .padding(.trailing, 12)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .background(backgroundColors.primary)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color(.Separator.secondary), lineWidth: 0.33)
                }
                .shadow(color: Color.black.opacity(0.04), radius: 10, y: 4)
                .padding(.bottom, 50 + 16)
                .padding(.horizontal, 16)
                .opacity(isExpanded ? 1 : 0)
            }
        }
        .onChange(of: toast) { newValue in
            pendingTask?.cancel()
            
            if let newValue {
                withAnimation {
                    lastToast = newValue
                    isPresented = true
                }
            } else {
                pendingTask = Task {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    withAnimation {
                        isPresented = false
                        lastToast = nil
                        pendingTask = nil
                    }
                }
            }
        }
    }
}

// MARK: - UINC edge swipe enable

extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        if #available(iOS 26.0, *) {
            // swipe works from any point if back button is not disabled
            // which is unnecessary with default luquid back button
        } else {
            // interactivePopGestureRecognizer?.delegate = nil
            interactivePopGestureRecognizer?.delegate = self
        }
    }
    
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return viewControllers.count > 1
    }
    
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
    
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return gestureRecognizer.isKind(of: UIScreenEdgePanGestureRecognizer.self)
    }
}

// MARK: - Model Extensions

extension AppTintColor {
    var asColor: Color {
        switch self {
        case .primary:  Color(.Theme.primary)
        case .purple:   Color(.Theme.purple)
        case .lettuce:  Color(.Theme.lettuce)
        case .orange:   Color(.Theme.orange)
        case .pink:     Color(.Theme.pink)
        case .scarlet:  Color(.Theme.scarlet)
        case .sky:      Color(.Theme.sky)
        case .yellow:   Color(.Theme.yellow)
        }
    }
}

extension APIConnectionState {
    var description: String {
        return rawValue
    }
    
    var color: Color {
        switch self {
        case .disconnected: .red
        case .connecting:   .yellow
        case .ready:        .green
        case .uploadLock:   .cyan
        case .uploading:    .blue
        @unknown default:   fatalError()
        }
    }
}

// MARK: - Previews

#Preview {
    AppView(
        store: Store(
            initialState: AppFeature.State()
        ) {
            AppFeature()
        }
    )
}

@available(iOS 26.0, *)
extension LiquidTabView {
    private func getNavigation() -> Store<PageNavigationFeature.State, PageNavigationFeature.Action>? {
        switch store.selectedTab {
        case .articles:
            return getPage(for: store.scope(\.articlesTab, action: \.articlesTab))
        case .favorites:
            return getPage(for: store.scope(\.favoritesTab, action: \.favoritesTab))
        case .forum:
            return getPage(for: store.scope(\.forumTab, action: \.forumTab))
        case .bookmarks:
            return getPage(for: store.scope(\.bookmarksTab, action: \.bookmarksTab))
        case .more:
            return getPage(for: store.scope(\.moreTab, action: \.moreTab))
        }
    }
    
    private func getPage(
        for tab: Store<StackTab.State, StackTab.Action>
    ) -> Store<PageNavigationFeature.State, PageNavigationFeature.Action>? {
        if tab.path.isEmpty {
            return getFeature(for: tab.scope(\.root, action: \.root))
        } else if let id = tab.path.ids.last, let path = tab.scope(\.path[id: id], action: \.path[id: id]) {
            return getFeature(for: path)
        } else {
            return nil
        }
    }
    
    private func getFeature(
        for store: Store<Path.State, Path.Action>
    ) -> Store<PageNavigationFeature.State, PageNavigationFeature.Action>? {
        switch store.case {
        case let .favorites(store):
            return store.scope(\.pageNavigation, action: \.pageNavigation)
            
        case let .forum(path):
            switch path.case {
            case let .forum(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            case let .topic(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            default:
                return nil
            }
            
        case let .more(path):
            switch path.case {
            case let .history(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            case let .mentions(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            default:
                return nil
            }
            
        case let .search(path):
            switch path.case {
            case let .searchResult(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            default:
                return nil
            }
            
        case let .tickets(path):
            switch path.case {
            case let .ticketsList(store):
                return store.scope(\.pageNavigation, action: \.pageNavigation)
            default:
                return nil
            }
            
        default:
            return nil
        }
    }
}

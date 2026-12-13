//
//  FavoritesScreen.swift
//  ForPDA
//
//  Created by Xialtal on 8.11.24.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import PageNavigationFeature
import SFSafeSymbols
import SharedUI
import Models

@ViewAction(for: FavoritesFeature.self)
public struct FavoritesScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<FavoritesFeature>
    @State private var navigationMinimized = false
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    private var shouldShowInlineNavigation: Bool {
        let isAnyFloatingNavigationEnabled = store.appSettings.floatingNavigation || store.appSettings.experimentalFloatingNavigation
        return store.pageNavigation.shouldShow && (!isLiquidGlass || !isAnyFloatingNavigationEnabled)
    }
    
    private var shouldShowFloatingNavigation: Bool {
        return isLiquidGlass && store.appSettings.floatingNavigation && !store.appSettings.experimentalFloatingNavigation
    }
    
    // MARK: - Init

    public init(store: StoreOf<FavoritesFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()

                if store.shouldShowEmptyState {
                    EmptyFavorites()
                } else if !store.isLoading {
                    List {
                        if !store.favoritesImportant.isEmpty {
                            FavoritesSection(favorites: store.favoritesImportant, important: true)
                        }
                        
                        FavoritesSection(favorites: store.favorites, important: false)
                    }
                    .scrollContentBackground(.hidden)
                    ._inScrollContentDetector(isEnabled: shouldShowFloatingNavigation, state: $navigationMinimized)
                    .refreshable {
                        await send(.onRefresh).finish()
                    }
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .navigationTitle(Text("Favorites", bundle: .module))
            ._toolbarTitleDisplayMode(.large)
            .safeAreaInset(edge: .bottom) {
                if shouldShowFloatingNavigation {
                    PageNavigation(
                        store: store.scope(\.pageNavigation, action: \.pageNavigation),
                        minimized: $navigationMinimized
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
            .animation(.default, value: store.favoritesImportant)
            .animation(.default, value: store.favorites)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if store.isUserAuthorized {
                        Menu {
                            ContextButton(
                                text: LocalizedStringResource("Sort", bundle: .module),
                                symbol: .line3HorizontalDecrease
                            ) {
                                send(.contextOptionMenu(.sort))
                            }
                            
                            ContextButton(
                                text: LocalizedStringResource("Read All", bundle: .module),
                                symbol: .checkmarkCircle
                            ) {
                                send(.contextOptionMenu(.markAllAsRead))
                            }
                        } label: {
                            Image(systemSymbol: .ellipsisCircle)
                        }
                    }
                }
            }
            .fittedSheet(
                item: $store.scope(\.$sort, action: \.sort),
                embedIntoNavStack: true
            ) { store in
                SortView(store: store)
                    .tracking(for: SortView.self, fullDisplay: .onAppear)
            }
            .onFirstAppear {
                send(.onFirstAppear)
            } onNextAppear: {
                send(.onNextAppear)
            }
        }
    }
    
    // MARK: - Options Menu
    
    private func CommonContextMenu(favorite: FavoriteInfo) -> some View {
        VStack(spacing: 0) {
            Section {
                ContextButton(
                    text: favorite.isImportant
                    ? LocalizedStringResource("From Important", bundle: .module)
                    : LocalizedStringResource("To Important", bundle: .module),
                    symbol: favorite.isImportant ? .heartFill : .heart
                ) {
                    send(.commonContextMenu(
                        .setImportant(favorite.topic.id, favorite.isImportant ? false : true),
                        favorite.isForum
                    ))
                }
                
                if favorite.topic.isUnread {
                    ContextButton(
                        text: LocalizedStringResource("Mark As Read", bundle: .module),
                        symbol: .checkmarkCircle
                    ){
                        send(.commonContextMenu(.markRead(favorite.id), favorite.isForum))
                    }
                }
            }
            
            Section {
                ContextButton(text: LocalizedStringResource("Copy Link", bundle: .module), symbol: .docOnDoc) {
                    send(.commonContextMenu(.copyLink(favorite.topic.id), favorite.isForum))
                }
                
                ContextButton(text: LocalizedStringResource("Delete", bundle: .module), symbol: .trash) {
                    send(.commonContextMenu(.delete(favorite.topic.id), favorite.isForum))
                }
            }
        }
    }
    
    // MARK: - Topic Context Menu
    
    private func TopicContextMenu(favorite: FavoriteInfo) -> some View {
        VStack(spacing: 0) {
            Section {
                switch store.appSettings.topicOpeningStrategy {
                case .first:
                    ContextButton(
                        text: LocalizedStringResource("Go To End", bundle: .module),
                        symbol: .chevronRight2
                    ) {
                        send(.topicContextMenu(.goToEnd, favorite))
                    }
                case .last, .unread:
                    ContextButton(
                        text: LocalizedStringResource("Go To First", bundle: .module),
                        symbol: .chevronRight2
                    ) {
                        send(.topicContextMenu(.goToFirst, favorite))
                    }
                }
                
                ContextButton(
                    text: LocalizedStringResource("Notify Hat Update", bundle: .module),
                    symbol: favorite.isNotifyHatUpdate ? .flagFill : .flag
                ) {
                    send(.topicContextMenu(.notifyHatUpdate(favorite.flag), favorite))
                }
                
                Menu {
                    ContextButton(
                        text: LocalizedStringResource("Always", bundle: .module),
                        symbol: favorite.notify == .always ? .bellFill : .bell
                    ) {
                        send(.topicContextMenu(.notify(favorite.flag, .always), favorite))
                    }
                    
                    ContextButton(
                        text: LocalizedStringResource("Once", bundle: .module),
                        symbol: favorite.notify == .once ? .bellBadgeFill : .bellBadge
                    ) {
                        send(.topicContextMenu(.notify(favorite.flag, .once), favorite))
                    }
                    
                    ContextButton(
                        text: LocalizedStringResource("Do Not", bundle: .module),
                        symbol: favorite.notify == .doNot ? .bellSlashFill : .bellSlash
                    ) {
                        send(.topicContextMenu(.notify(favorite.flag, .doNot), favorite))
                    }
                } label: {
                    HStack {
                        Text("Notify Type", bundle: .module)
                        NotifyTypeIcon(type: favorite.notify)
                    }
                }
            }
        }
    }
    
    // MARK: - Favorites Section
    
    @ViewBuilder
    private func FavoritesSection(favorites: [FavoriteInfo], important: Bool) -> some View {
        Section {
            if shouldShowInlineNavigation {
                Navigation(isShown: !important)
            }
            
            ForEach(Array(favorites.enumerated()), id: \.element) { index, favorite in
                let radius: CGFloat = isLiquidGlass ? 24 : 10
                Group {
                    if favorite.isForum {
                        ForumRow(
                            title: favorite.topic.name,
                            isUnread: favorite.topic.isUnread,
                            onAction: {
                                send(.favoriteTapped(favorite, showUnread: false))
                            }
                        )
                    } else {
                        TopicRow(
                            title: .plain(favorite.topic.name),
                            date: favorite.topic.lastPost.date,
                            username: favorite.topic.lastPost.username,
                            isClosed: favorite.topic.isClosed,
                            isUnread: favorite.topic.isUnread,
                            isHatUpdated: favorite.isHatUpdated,
                            hasHatUpdateTracking: favorite.isNotifyHatUpdate,
                            onAction: { unreadTapped in
                                send(.favoriteTapped(favorite, showUnread: unreadTapped))
                            }
                        )
                    }
                }
                .contextMenu {
                    if !favorite.isForum {
                        TopicContextMenu(favorite: favorite)
                    }
                    
                    Section {
                        CommonContextMenu(favorite: favorite)
                    }
                }
                .listRowBackground(
                    backgroundColors.tertiary
                        .clipShape(
                            .rect(
                                topLeadingRadius: index == 0 ? radius : 0,
                                bottomLeadingRadius: index == favorites.count - 1 ? radius : 0,
                                bottomTrailingRadius: index == favorites.count - 1 ? radius : 0,
                                topTrailingRadius: index == 0 ? radius : 0
                            )
                        )
                )
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            
            if shouldShowInlineNavigation {
                Navigation(isShown: !important)
            }
        } header: {
            if !favorites.isEmpty {
                Header(title: important
                       ? LocalizedStringKey("Important")
                       : LocalizedStringKey("Topics / Forums"))
            }
        }
        .listRowBackground(backgroundColors.tertiary)
    }
    
    // MARK: - Navigation
    
    @ViewBuilder
    private func Navigation(isShown: Bool) -> some View {
        if isShown, store.pageNavigation.shouldShow {
            PageNavigation(store: store.scope(\.pageNavigation, action: \.pageNavigation))
                .listRowBackground(Color.clear)
                .padding(.bottom, 4)
        }
    }
    
    // MARK: - Notify Type Icon
    
    @ViewBuilder
    private func NotifyTypeIcon(type: FavoriteInfo.Notify) -> some View {
        let icon: SFSymbol = switch type {
        case .always: .bellFill
        case .once: .bellBadgeFill
        case .doNot: .bellSlashFill
        }

        Image(systemSymbol: icon)
    }
    
    // MARK: - Header
    
    @ViewBuilder
    private func Header(title: LocalizedStringKey) -> some View {
        Text(title, bundle: .module)
            .font(.subheadline)
            .foregroundStyle(Color(.Labels.teritary))
            .textCase(nil)
            .offset(x: -16)
            .padding(.bottom, 4)
    }
    
    //MARK: - Empty View
    
    @ViewBuilder
    private func EmptyFavorites() -> some View {
        VStack(spacing: 0) {
            Image(systemSymbol: .bookmark)
                .font(.title)
                .foregroundStyle(tintColor)
                .frame(width: 48, height: 48)
                .padding(.bottom, 8)
            
            Text("No favorites", bundle: .module)
                .font(.title3)
                .bold()
                .foregroundColor(Color(.Labels.primary))
                .padding(.bottom, 6)
            
            Text("Save something from the forum here", bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(.Labels.teritary))
                .frame(maxWidth: UIScreen.main.bounds.width * 0.7)
                .padding(.horizontal, 55)
        }
    }
}

// MARK: - Previews

#Preview {
    @Shared(.userSession) var userSession
    $userSession.withLock { $0 = .mock }
    
    return NavigationStack {
        FavoritesScreen(
            store: Store(
                initialState: FavoritesFeature.State(
                    favorites: [.mock, .mockUnread]
                )
            ) {
                FavoritesFeature()
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
    .tint(Color(.Theme.primary))
}

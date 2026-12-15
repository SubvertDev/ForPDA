//
//  ForumScreen.swift
//  ForPDA
//
//  Created by Xialtal on 25.10.24.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import PageNavigationFeature
import SFSafeSymbols
import SharedUI
import Models
import BBBuilder
import FormFeature
import ForumStatFeature
import ForumMergeFeature
import ForumMoveFeature
import TopicEditFeature

@ViewAction(for: ForumFeature.self)
public struct ForumScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<ForumFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    @State private var navigationMinimized = false
    
    private var shouldShowInlineNavigation: Bool {
        let isAnyFloatingNavigationEnabled = store.appSettings.floatingNavigation || store.appSettings.experimentalFloatingNavigation
        return store.pageNavigation.shouldShow && (!isLiquidGlass || !isAnyFloatingNavigationEnabled)
    }
    
    private var shouldShowFloatingNavigation: Bool {
        return isLiquidGlass && store.appSettings.floatingNavigation && !store.appSettings.experimentalFloatingNavigation
    }
    
    // MARK: - Init
    
    public init(store: StoreOf<ForumFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                if let forum = store.forum, !store.isLoadingTopics {
                    List {
                        if let globalAnnouncement = forum.globalAnnouncementAttributed {
                            GlobalAnnouncementRow(announce: globalAnnouncement)
                        }
                        
                        if !forum.subforums.isEmpty {
                            SubforumsSection(subforums: forum.subforums)
                        }
                        
                        if !forum.announcements.isEmpty {
                            AnnouncmentsSection(announcements: forum.announcements)
                        }

                        if !store.topicsPinned.isEmpty {
                            TopicsSection(topics: store.topicsPinned, pinned: true)
                        }
                        
                        if !store.topics.isEmpty {
                            TopicsSection(topics: store.topics, pinned: false)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    ._inScrollContentDetector(isEnabled: shouldShowFloatingNavigation, state: $navigationMinimized)
                    .refreshable {
                        await send(.onRefresh).finish()
                    }
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .animation(.default, value: store.forum)
            .animation(.default, value: store.sectionsExpandState)
            .animation(.default, value: store.multiSelectionMode)
            .navigations(store: store)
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
            .toolbar {
                Toolbar()
            }
            .onFirstAppear {
                send(.onFirstAppear)
            } onNextAppear: {
                send(.onNextAppear)
            }
        }
    }
    
    // MARK: - Options Menu
    
    @ViewBuilder
    private func OptionsMenu() -> some View {
        Menu {
            if let forum = store.forum {
                if forum.canCreateTopic {
                    Section {
                        ContextButton(text: LocalizedStringResource("Create Topic", bundle: .module), symbol: .plusCircle) {
                            send(.contextOptionMenu(.createTopic))
                        }
                    }
                }
                
                CommonContextMenu(
                    id: forum.id,
                    isFavorite: forum.isFavorite,
                    isUnread: false,
                    isForum: true
                )
                
                if store.isUserAuthorized {
                    Section {
                        ContextButton(text: LocalizedStringResource("Add to bookmarks", bundle: .module), symbol: .bookmark) {
                            send(.contextOptionMenu(.toBookmarks))
                        }
                    }
                }
                
                if forum.canModerate {
                    Section {
                        ContextButton(text: LocalizedStringResource("Forum Tickets", bundle: .module), symbol: .exclamationmarkBubble) {
                            send(.contextOptionMenu(.tickets))
                        }
                    }
                }
            }
        } label: {
            Image(systemSymbol: .ellipsisCircle)
        }
    }
    
    // MARK: - Global Announcement Row
    
    @ViewBuilder
    private func GlobalAnnouncementRow(announce: NSAttributedString) -> some View {
        RichText(text: announce, onUrlTap: { url in
            send(.globalAnnouncementUrlTapped(url))
        })
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background {
            if #available(iOS 26, *) {
                ConcentricRectangle()
                    .fill(backgroundColors.tertiary)
            } else {
                RoundedRectangle(cornerRadius: 14)
                    .fill(backgroundColors.tertiary)
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0))
        .disabled(store.isMultiSelectionMode)
    }
    
    // MARK: - Topics
    
    @ViewBuilder
    private func TopicsSection(topics: [TopicInfo], pinned: Bool) -> some View {
        let supportsMultiSelection = store.multiSelectionMode == (pinned ? .pinnedTopics : .topics)
        Section {
            if store.sectionsExpandState.value(for: pinned ? .pinnedTopics : .topics) {
                Navigation(pinned: pinned)
                
                ForEach(Array(topics.enumerated()), id: \.element) { index, topic in
                    WithPerceptionTracking {
                        let radius: CGFloat = isLiquidGlass ? 24 : 10
                        HStack(spacing: 10) {
                            if supportsMultiSelection {
                                let selected = if pinned {
                                    store.selectedTopicsPinned.contains(topic)
                                } else {
                                    store.selectedTopics.contains(topic)
                                }
                                
                                Toggle(isOn: Binding(get: { selected }, set: { _ in
                                    send(.topicSelectionTapped(topic))
                                })) {}
                                .toggleStyle(CheckBoxToggleStyle())
                                .transition(.move(edge: .leading).combined(with: .opacity))
                            }
                            
                            TopicRow(
                                title: .plain(topic.name),
                                date: topic.lastPost.date,
                                username: topic.lastPost.username,
                                isMoved: topic.isMoved,
                                isClosed: topic.isClosed,
                                isUnread: topic.isUnread
                            ) { unreadTapped in
                                send(.topicTapped(topic, showUnread: unreadTapped))
                            }
                            .highPriorityGesture(
                                TapGesture().onEnded {
                                    send(.topicSelectionTapped(topic))
                                },
                                isEnabled: store.isMultiSelectionMode
                            )
                            .contextMenu {
                                if !store.isMultiSelectionMode {
                                    TopicContextMenu(topic: topic)
                                    
                                    Section {
                                        if !topic.isMoved {
                                            CommonContextMenu(
                                                id: topic.id,
                                                isFavorite: topic.isFavorite,
                                                isUnread: topic.isUnread,
                                                isForum: false
                                            )
                                        }
                                        
                                        if topic.canModerate {
                                            Menu {
                                                TopicToolsContextMenu(
                                                    topicId: .id(topic),
                                                    isPinned: topic.isPinned,
                                                    isHidden: topic.isHidden,
                                                    isClosed: topic.isClosed,
                                                    canDelete: topic.canDelete
                                                )
                                            } label: {
                                                HStack {
                                                    Text("Tools", bundle: .module)
                                                    Image(systemSymbol: .shield)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.leading, supportsMultiSelection && store.isMultiSelectionMode ? 10 : 16)
                        .listRowBackground(
                            backgroundColors.tertiary
                                .clipShape(.rect(
                                    topLeadingRadius: index == 0 ? radius : 0, bottomLeadingRadius: index == topics.count - 1 ? radius : 0,
                                    bottomTrailingRadius: index == topics.count - 1 ? radius : 0, topTrailingRadius: index == 0 ? radius : 0
                                ))
                        )
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { [isMultiSelection = store.isMultiSelectionMode] _ in
                    guard supportsMultiSelection else { return 0 }
                    return isMultiSelection ? 42 : 0
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                
                Navigation(pinned: pinned)
            }
        } header: {
            Header(
                title: pinned ? "Pinned topics" : "Topics",
                section: pinned ? .pinnedTopics : .topics
            )
        }
        .listRowBackground(backgroundColors.tertiary)
        .disabled(store.isMultiSelectionMode && !supportsMultiSelection)
    }
    
    // MARK: - Topic Context Menu
    
    @ViewBuilder
    private func TopicContextMenu(topic: TopicInfo) -> some View {
        Section {
            ContextButton(text: LocalizedStringResource("Open", bundle: .module), symbol: .eye) {
                send(.contextTopicMenu(.open, topic))
            }
            
            WithPerceptionTracking {
                let isSelectAvailable = topic.isPinned ? store.topicsPinned.count > 1 : store.topics.count > 1
                if let forum = store.forum, forum.canModerate, isSelectAvailable {
                    Section {
                        ContextButton(text: LocalizedStringResource("Select", bundle: .module), symbol: .checkmarkCircle) {
                            send(.contextTopicMenu(.select, topic))
                        }
                    }
                }
            }
            
            Section {
                ContextButton(text: LocalizedStringResource("Go To End", bundle: .module), symbol: .chevronRight2) {
                    send(.contextTopicMenu(.goToEnd, topic))
                }
                
                if topic.canEdit {
                    ContextButton(text: LocalizedStringResource("Edit", bundle: .module), symbol: .squareAndPencil) {
                        send(.contextTopicMenu(.edit, topic))
                    }
                }
            }
        }
    }
    
    // MARK: - Topic Tools Context Menu
    
    @ViewBuilder
    private func TopicToolsContextMenu(
        topicId: ForumTopicToolsContextMenuAction.TopicId,
        isPinned: Bool = false,
        isHidden: Bool = false,
        isClosed: Bool = false,
        canDelete: Bool = false
    ) -> some View {
        Section {
            ContextButton(
                text: isPinned
                ? LocalizedStringResource("Unpin", bundle: .module)
                : LocalizedStringResource("Pin", bundle: .module),
                symbol: isPinned ? .pinFill : .pin
            ) {
                send(.contextTopicToolsMenu(.modify(.pin, isPinned), topicId))
            }
            
            ContextButton(
                text: isHidden
                ? LocalizedStringResource("Remove Hide", bundle: .module)
                : LocalizedStringResource("Hide", bundle: .module),
                symbol: isHidden ? .eyeSlashFill : .eyeSlash
            ) {
                send(.contextTopicToolsMenu(.modify(.hide, isHidden), topicId))
            }
            
            if case .multi = topicId {
                ContextButton(
                    text: LocalizedStringResource("Remove Hide", bundle: .module),
                    symbol: .eyeFill
                ) {
                    send(.contextTopicToolsMenu(.modify(.hide, true), topicId))
                }
            }
            
            ContextButton(
                text: isClosed
                ? LocalizedStringResource("Open", bundle: .module)
                : LocalizedStringResource("Close", bundle: .module),
                symbol: isClosed ? .lockFill : .lock
            ) {
                send(.contextTopicToolsMenu(.modify(.close, isClosed), topicId))
            }
            
            if case .multi = topicId {
                ContextButton(
                    text: LocalizedStringResource("Open", bundle: .module),
                    symbol: .lockOpenFill
                ) {
                    send(.contextTopicToolsMenu(.modify(.close, true), topicId))
                }
            }
        }
        
        Section {
            ContextButton(
                text: LocalizedStringResource("Move", bundle: .module),
                symbol: .arrowRight
            ) {
                send(.contextTopicToolsMenu(.move, topicId))
            }
            
            if case .multi = topicId {
                ContextButton(
                    text: LocalizedStringResource("Merge", bundle: .module),
                    symbol: .trayAndArrowDown
                ) {
                    send(.contextTopicToolsMenu(.merge, topicId))
                }
            }
        }
        
        if canDelete {
            Button(role: .destructive) {
                send(.contextTopicToolsMenu(.modify(.delete, false), topicId))
            } label: {
                HStack {
                    Text("Delete", bundle: .module)
                    Image(systemSymbol: .trash)
                }
            }
            .tint(.red)
        }
    }
    
    // MARK: - Navigation
    
    @ViewBuilder
    private func Navigation(pinned: Bool) -> some View {
        if !pinned, shouldShowInlineNavigation {
            PageNavigation(store: store.scope(\.pageNavigation, action: \.pageNavigation))
                .listRowBackground(Color.clear)
                .padding(.bottom, 4)
        }
    }
    
    // MARK: - Subforums section
    
    @ViewBuilder
    private func SubforumsSection(subforums: [ForumInfo]) -> some View {
        Section {
            if store.sectionsExpandState.value(for: .subforums) {
                ForEach(subforums) { forum in
                    WithPerceptionTracking {
                        ForumRow(title: forum.name, isUnread: forum.isUnread) {
                            if let redirectUrl = forum.redirectUrl {
                                send(.subforumRedirectTapped(redirectUrl))
                            } else {
                                send(.subforumTapped(forum))
                            }
                        }
                        .contextMenu {
                            Section {
                                CommonContextMenu(
                                    id: forum.id,
                                    isFavorite: forum.isFavorite,
                                    isUnread: forum.isUnread,
                                    isForum: true
                                )
                            }
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
        } header: {
            Header(title: "Subforums", section: .subforums)
        }
        .listRowBackground(backgroundColors.tertiary)
        .disabled(store.isMultiSelectionMode)
    }
    
    // MARK: - Announcements section
    
    @ViewBuilder
    private func AnnouncmentsSection(announcements: [AnnouncementInfo]) -> some View {
        Section {
            if store.sectionsExpandState.value(for: .announcements) {
                ForEach(announcements) { announcement in
                    ForumRow(title: announcement.name, isUnread: false) {
                        send(.announcementTapped(id: announcement.id, name: announcement.name))
                    }
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
        } header: {
            Header(title: "Announcements", section: .announcements)
        }
        .listRowBackground(backgroundColors.tertiary)
        .disabled(store.isMultiSelectionMode)
    }
    
    @ViewBuilder
    private func CommonContextMenu(id: Int, isFavorite: Bool, isUnread: Bool, isForum: Bool) -> some View {
        ContextButton(text: LocalizedStringResource("Copy Link", bundle: .module), symbol: .docOnDoc) {
            send(.contextCommonMenu(.copyLink, id, isForum))
        }
        
        ContextButton(text: LocalizedStringResource("Open In Browser", bundle: .module), symbol: .safari) {
            send(.contextCommonMenu(.openInBrowser, id, isForum))
        }
        
        if store.isUserAuthorized, isUnread {
            ContextButton(text: LocalizedStringResource("Mark Read", bundle: .module), symbol: .checkmarkCircle) {
                send(.contextCommonMenu(.markRead, id, isForum))
            }
        }
        
        Section {
            if store.isUserAuthorized {
                ContextButton(
                    text: isFavorite
                    ? LocalizedStringResource("Remove from favorites", bundle: .module)
                    : LocalizedStringResource("Add to favorites", bundle: .module),
                    symbol: isFavorite ? .starFill : .star
                ) {
                    send(.contextCommonMenu(.setFavorite(isFavorite), id, isForum))
                }
            }
            
            if isForum {
                ContextButton(text: LocalizedStringResource("About Forum", bundle: .module), symbol: .infoCircle) {
                    send(.contextCommonMenu(.stat, id, isForum))
                }
            }
        }
    }
    
    // MARK: - Toolbar
    
    @ToolbarContentBuilder
    private func Toolbar() -> some ToolbarContent {
        WithPerceptionTracking {
            if !store.isMultiSelectionMode {
                ToolbarItem {
                    Button {
                        send(.searchButtonTapped)
                    } label: {
                        Image(systemSymbol: .magnifyingglass)
                    }
                }
                
                if #available(iOS 26.0, *) {
                    ToolbarSpacer()
                }
                
                ToolbarItem {
                    OptionsMenu()
                }
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        send(.disableMultiSelectionModeButtonTapped)
                    } label: {
                        if isLiquidGlass {
                            Image(systemSymbol: .xmark)
                        } else {
                            Text("Cancel", bundle: .module)
                        }
                    }
                }
                
                ToolbarItem {
                    Menu {
                        let isPinned = store.multiSelectionMode == .pinnedTopics
                        TopicToolsContextMenu(
                            topicId: .multi(pinned: isPinned),
                            isPinned: isPinned,
                            canDelete: true
                        )
                    } label: {
                        Image(systemSymbol: .ellipsisCircle)
                            .foregroundStyle(
                                store.isMultiSelectionMenuDisabled
                                ? Color(.Labels.teritary)
                                : tintColor
                            )
                    }
                    .disabled(store.isMultiSelectionMenuDisabled)
                }
            }
        }
    }
    
    // MARK: - Header
    
    @ViewBuilder
    private func Header(
        title: LocalizedStringKey,
        section: ForumFeature.SectionExpand.Kind
    ) -> some View {
        Button {
            send(.sectionExpandTapped(section))
        } label: {
            Text(title, bundle: .module)
                .font(.subheadline)
                .foregroundStyle(Color(.Labels.teritary))
                .textCase(nil)
                .offset(x: -16)
            
            Spacer()
            
            Image(systemSymbol: .chevronUp)
                .font(.body)
                .foregroundStyle(Color(.Labels.quaternary))
                .rotationEffect(.degrees(store.sectionsExpandState.value(for: section) ? 0 : -180))
                .offset(x: 16)
        }
    }
}

// MARK: - Navigation Modifier

struct NavigationModifier: ViewModifier {
    
    @Perception.Bindable private var store: StoreOf<ForumFeature>
    @Environment(\.tintColor) private var tintColor
    
    private var title: String {
        return store.forumName ?? String(localized: "Loading...", bundle: .module)
    }
    
    init(store: StoreOf<ForumFeature>) {
        self.store = store
    }
    
    func body(content: Content) -> some View {
        WithPerceptionTracking {
            content
                .navigationTitle(Text(navigationTitleText()))
                .navigationBarBackButtonHidden(store.isMultiSelectionMode)
                ._toolbarTitleDisplayMode(.large)
                .alert($store.scope(\.$destination, action: \.destination).alert)
                .modifier(FullScreenCoverModifier(store: store))
                .modifier(SheetModifier(store: store))
        }
    }
    
    private func navigationTitleText() -> String {
        if let mode = store.multiSelectionMode {
            let count = switch mode {
            case .topics: store.selectedTopics.count
            case .pinnedTopics: store.selectedTopicsPinned.count
            }
            guard count > 1 else {
                return String(localized: "Select topics", bundle: .module)
            }
            return String(localized: "Topics selected \(count)", bundle: .module)
        }
        return title
    }
    
    struct FullScreenCoverModifier: ViewModifier {
        @Perception.Bindable private var store: StoreOf<ForumFeature>
        @Environment(\.tintColor) private var tintColor
        
        init(store: StoreOf<ForumFeature>) {
            self.store = store
        }
        
        func body(content: Content) -> some View {
            WithPerceptionTracking {
                content
                    .fullScreenCover(item: $store.scope(\.$destination, action: \.destination).form) { store in
                        NavigationStack {
                            FormScreen(store: store)
                                .tracking(for: FormScreen.self)
                        }
                    }
            }
        }
    }
    
    struct SheetModifier: ViewModifier {
        @Perception.Bindable private var store: StoreOf<ForumFeature>
        @Environment(\.tintColor) private var tintColor
        
        init(store: StoreOf<ForumFeature>) {
            self.store = store
        }
        
        func body(content: Content) -> some View {
            WithPerceptionTracking {
                content
                    .sheet(item: $store.scope(\.$destination, action: \.destination).stat) { store in
                        NavigationStack {
                            ForumStatView(store: store)
                                .tracking(for: ForumStatView.self)
                        }
                    }
                    .sheet(item: $store.scope(\.$destination, action: \.destination).edit) { store in
                        NavigationStack {
                            TopicEditView(store: store)
                                .tracking(for: TopicEditView.self, fullDisplay: .onAppear)
                        }
                    }
                    .sheet(item: $store.scope(\.$destination, action: \.destination).merge) { store in
                        NavigationStack {
                            ForumMergeView(store: store)
                                .tracking(for: ForumMergeView.self, fullDisplay: .onAppear)
                        }
                    }
                    .fittedSheet(
                        item: $store.scope(\.$destination, action: \.destination).move,
                        embedIntoNavStack: true
                    ) { store in
                        ForumMoveView(store: store)
                            .tracking(for: ForumMoveView.self, fullDisplay: .onAppear)
                    }
            }
        }
    }
}

// MARK: - Extensions

extension Bundle {
    static var models: Bundle? {
        return Bundle.allBundles.first(where: { $0.bundlePath.contains("Models") })
    }
}

extension View {
    func navigations(store: StoreOf<ForumFeature>) -> some View {
        self.modifier(NavigationModifier(store: store))
    }
}

extension Forum {
    var globalAnnouncementAttributed: NSAttributedString? {
        guard !globalAnnouncement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return BBRenderer().render(text: globalAnnouncement)
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        ForumScreen(
            store: Store(
                initialState: ForumFeature.State.init(
                    forumId: 0,
                    forumName: "Test name"
                )
            ) {
                ForumFeature()
            }
        )
    }
}

//
//  SearchResultView.swift
//  ForPDA
//
//  Created by Xialtal on 24.11.25.
//

import SwiftUI
import ComposableArchitecture
import Models
import SharedUI
import PageNavigationFeature
import BBBuilder

@ViewAction(for: SearchResultFeature.self)
public struct SearchResultScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<SearchResultFeature>
    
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
    
    public init(store: StoreOf<SearchResultFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                if !store.isLoading {
                    if !store.content.isEmpty {
                        Results()
                            ._inScrollContentDetector(isEnabled: shouldShowFloatingNavigation, state: $navigationMinimized)
                    } else {
                        NothingFound()
                    }
                }
            }
            .overlay {
                if store.isLoading {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .navigationTitle(Text("Search", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .background(backgroundColors.primary)
            .toolbar {
                if store.search.on != .site {
                    ToolbarItem {
                        OptionsMenu()
                    }
                }
            }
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
            .onFirstAppear {
                send(.onFirstAppear)
            }
        }
    }
    
    // MARK: - Options Menu
    
    @ViewBuilder
    private func OptionsMenu() -> some View {
        Menu {
            ContextButton(text: LocalizedStringResource("Copy Link", bundle: .module), symbol: .docOnDoc) {
                send(.contextMenu(.copyLink))
            }
        } label: {
            Image(systemSymbol: .ellipsisCircle)
        }
    }
    
    // MARK: - Search Content Section
    
    @ViewBuilder
    private func Results() -> some View {
        if store.content.contains(where: { if case .topic = $0 { true } else { false } }) {
            List {
                Navigation()
                Section {
                    ResultRows()
                }
                .listSectionSeparator(.hidden)
                Navigation()
            }
            .scrollContentBackground(.hidden)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    Navigation()
                    ResultRows()
                    Navigation()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func ResultRows() -> some View {
        ForEach(Array(store.content.enumerated()), id: \.offset) { index, type in
            switch type {
            case .post(let post):
                VStack(spacing: 0) {
                    PostRow(post)
                        .padding(.horizontal, 16)
                        .background(post.colorMask(backgroundColors: backgroundColors))

                    PostSeparator()
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())

            case .topic(let topic):
                TopicRow(index, topic)

            case .article(let article):
                ArticleRow(article)
                    .padding(.horizontal, 16)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
            }
        }
    }
    
    // MARK: - Post Row
    
    private func PostRow(_ post: UIContent.UIHybridPost) -> some View {
        VStack(alignment: .leading) {
            Button {
                send(.topicTapped(post.topicId, false))
            } label: {
                if !post.topicName.isEmpty {
                    RichText(
                        text: makeAttributed("[b]\(post.topicName.fixBackgroundBBCode())[/b]", .subheadline)!,
                        isSelectable: false
                    )
                } else {
                    Text("<Access denied>", bundle: .module)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(tintColor)
                }
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)
            .padding(.top, 8)
            
            WithPerceptionTracking {
                let userSessionInfo: UserSessionInfo? = if let user = store.userSessionInfo {
                    UserSessionInfo(postsCount: user.replies, group: user.group)
                } else { nil }
                PostRowView(
                    state: .init(
                        post: post.post,
                        userSessionInfo: userSessionInfo
                    ),
                    action: { _ in },
                    menuAction: { _ in },
                    toolsMenuAction: { _ in }
                )
                .highPriorityGesture(
                    TapGesture()
                        .onEnded {
                            send(.postTapped(post.topicId, post.id))
                        }
                )
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 16)
        .disabled(post.topicName.isEmpty && post.isDisabled)
    }

    @ViewBuilder
    private func PostSeparator() -> some View {
        Rectangle()
            .foregroundStyle(backgroundColors.tertiary)
            .frame(height: 10)
    }
    
    // MARK: - Topic Row
    
    private func TopicRow(_ index: Int, _ topic: TopicInfo) -> some View {
        WithPerceptionTracking {
            let radius: CGFloat = isLiquidGlass ? 24 : 10
            let isLastRow = index == store.content.count - 1
            SharedUI.TopicRow(
                title: .render(makeAttributed(topic.name.fixBackgroundBBCode(), .body)!),
                date: topic.lastPost.date,
                username: topic.lastPost.username,
                isClosed: topic.isClosed,
                isUnread: topic.isUnread,
                onAction: { isUnreadTapped in
                    send(.topicTapped(topic.id, isUnreadTapped))
                }
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(
                backgroundColors.tertiary
                    .clipShape(
                        .rect(
                            topLeadingRadius: index == 0 ? radius : 0,
                            bottomLeadingRadius: isLastRow ? radius : 0,
                            bottomTrailingRadius: isLastRow ? radius : 0,
                            topTrailingRadius: index == 0 ? radius : 0
                        )
                    )
            )
        }
    }
    
    // MARK: - Article Row
    
    private func ArticleRow(_ article: ArticlePreview) -> some View {
        Button {
            send(.articleTapped(article))
        } label: {
            ArticleRowView(
                state: ArticleRowView.State(
                    id: article.id,
                    title: .render(makeAttributed(
                        "[b]\(article.title.fixBackgroundBBCode())[/b]",
                        store.appSettings.articlesListRowType == .short ? .callout : .title3
                    )!),
                    authorName: article.authorName,
                    imageUrl: article.imageUrl,
                    commentsAmount: article.commentsAmount,
                    date: article.date
                ),
                rowType: settingsToRow(store.appSettings.articlesListRowType),
                bundle: .module,
                isContextMenuSupported: false
            ) { _ in }
        }
        .buttonStyle(.plain)
        .padding(.bottom, 14)
        .background(backgroundColors.primary)
    }
    
    private func settingsToRow(_ rowType: AppSettings.ArticleListRowType) -> ArticleRowView.RowType {
        rowType == AppSettings.ArticleListRowType.normal ? ArticleRowView.RowType.normal : ArticleRowView.RowType.short
    }
    
    // MARK: - Navigation
    
    @ViewBuilder
    private func Navigation() -> some View {
        if shouldShowInlineNavigation {
            PageNavigation(store: store.scope(\.pageNavigation, action: \.pageNavigation))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(backgroundColors.primary)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())
        }
    }
    
    // MARK: - Nothing Found
    
    private func NothingFound() -> some View {
        VStack(spacing: 0) {
            Image(systemSymbol: .magnifyingglass)
                .font(.title)
                .foregroundStyle(tintColor)
                .frame(width: 48, height: 48)
                .padding(.bottom, 8)
            
            Text("Nothing found", bundle: .module)
                .font(.title3)
                .bold()
                .foregroundStyle(Color(.Labels.primary))
                .padding(.bottom, 6)
            
            Text("Try entering a different query or changing your search parameters", bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(.Labels.teritary))
                .frame(maxWidth: UIScreen.main.bounds.width * 0.7)
                .padding(.horizontal, 55)
        }
    }
}

// MARK: - Extensions

extension SearchResultScreen {
    func makeAttributed(_ text: String, _ font: UIFont.TextStyle) -> NSAttributedString? {
        guard !text.isEmpty else { return nil }
        return BBRenderer(baseAttributes: [.font: UIFont.preferredFont(forTextStyle: font)])
            .render(text: text)
    }
}

extension UIContent.UIHybridPost {
    var isDisabled: Bool {
        return !post.post.canModerate && (post.post.isDeleted || post.post.isHidden)
    }
    
    func colorMask(backgroundColors: BackgroundColors) -> Color {
        return if post.post.isDeleted {
            Color(.Background.quaternary)
        } else if post.post.isHidden {
            Color(.Main.redAlpha)
        } else {
            backgroundColors.primary
        }
    }
}

// MARK: - Previews

#Preview {
    NavigationStack {
        SearchResultScreen(
            store: Store(
                initialState: SearchResultFeature.State(
                    search: .mock
                ),
            ) {
                SearchResultFeature()
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

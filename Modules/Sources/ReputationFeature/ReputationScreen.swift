//
//  ReputationScreen.swift
//  ForPDA
//
//  Created by Рустам Ойтов on 11.07.2025.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import SharedUI
import Models
import FormFeature
import UserPunishmentFeature

@ViewAction(for: ReputationFeature.self)
public struct ReputationScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<ReputationFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    // MARK: - init
    
    public init(store: StoreOf<ReputationFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                VStack {
                    SegmentPicker()
                    
                    if store.isLoading {
                        Spacer()
                        PDALoader()
                            .frame(width: 24, height: 24)
                        Spacer()
                    } else {
                        ReputationSection()
                    }
                }
            }
            .alert($store.scope(\.$destination, action: \.destination).alert)
            .navigationTitle(Text("Reputation", bundle: .module))
            ._toolbarTitleDisplayMode(.inline)
            .fullScreenCover(item: $store.scope(\.$destination, action: \.destination).report) { store in
                NavigationStack {
                    FormScreen(store: store)
                        .tracking(for: FormScreen.self)
                }
            }
            .fullScreenCover(item: $store.scope(\.$destination, action: \.destination).punish) { store in
                NavigationStack {
                    UserPunishmentScreen(store: store)
                        .tracking(for: UserPunishmentScreen.self)
                }
            }
            .onAppear {
                send(.onAppear)
            }
        }
    }
    
    // MARK: - Reputation Section
    
    @ViewBuilder
    private func ReputationSection() -> some View {
        ZStack {
            backgroundColors.primary
                .ignoresSafeArea()
            
            if store.historyData.isEmpty {
                Spacer()
                EmptyReputation(isHistory: store.pickerSection == .history)
                Spacer()
            } else {
                List(store.historyData, id: \.self) { vote in
                    WithPerceptionTracking {
                        ReputationRow(vote: vote)
                            .listRowBackground(backgroundColors.primary)
                            .onAppear {
                                if let index = store.historyData.firstIndex(of: vote),
                                   index == store.historyData.count - 5 {
                                    send(.loadMore)
                                }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(backgroundColors.primary)
                .refreshable {
                    await send(.refresh).finish()
                }
            }
        }
    }
    
    // MARK: - Segment Picker
    
    @ViewBuilder
    private func SegmentPicker() -> some View {
        Picker(String(""), selection: $store.pickerSection) {
            Text("History", bundle: .module)
                .tag(ReputationFeature.PickerSection.history)
            Text(store.isOwnVotes ? "My votes" : "Left votes", bundle: .module)
                .tag(ReputationFeature.PickerSection.votes)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 18)
    }
    
    // MARK: - Reputation Row
    
    @ViewBuilder
    private func ReputationRow(vote: ReputationVote) -> some View {
        let authorId = store.pickerSection == .history ? vote.authorId : vote.toId
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button {
                    send(.profileTapped(authorId))
                } label: {
                    Text(store.pickerSection == .history ? vote.authorName : vote.toName)
                        .foregroundStyle(Color(.Labels.primary))
                        .font(.callout)
                        .bold()
                        .fontWeight(.semibold)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Text(LocalizedStringKey(vote.markLabel), bundle: .module)
                    .foregroundStyle(!vote.isDown ? tintColor : Color(.Labels.teritary))
                    .font(.caption)
                    .fontWeight(.medium)
                
                Image(systemSymbol: vote.arrowSymbol)
                    .foregroundStyle(!vote.isDown ? tintColor : Color(.Labels.teritary))
                    .font(.body)
            }
            
            HStack(spacing: 0) {
                Image(systemSymbol: vote.systemSymbol)
                    .foregroundStyle(Color(.Labels.teritary))
                    .font(.caption)
                    .padding(.trailing, 6)
                
                Button {
                    send(.sourceTapped(vote))
                } label: {
                    Text(vote.title)
                        .lineLimit(1)
                        .foregroundStyle(Color(.Labels.teritary))
                        .font(.caption)
                }
                .buttonStyle(.plain)
                
                Spacer()
            }
            .padding(.top, 4)
            
            Text(vote.reason)
                .foregroundStyle(Color(.Labels.primary))
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .padding(.vertical, 8)
            
            if let modified = vote.modified {
                Button {
                    send(.profileTapped(modified.userId))
                } label: {
                    ReputationModifiedBadge(modified)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 8)
            }
            
            HStack {
                Text(formatDate(vote.createdAt))
                    .foregroundStyle(Color(.Labels.teritary))
                    .font(.caption)
                
                Spacer()
                
                if store.isUserAuthorized {
                    Menu {
                        MenuButtons(vote: vote)
                    } label: {
                        Image(systemSymbol: .ellipsis)
                            .foregroundStyle(Color(.Labels.teritary))
                            .font(.body)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.leading, 12)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .contentShape(Rectangle())
        .background(backgroundColors.primary)
        .contextMenu {
            if store.isUserAuthorized {
                MenuButtons(vote: vote)
            }
        }
    }
    
    // MARK: - Reputation Modified Badge
    
    @ViewBuilder
    private func ReputationModifiedBadge(_ modified: ReputationVote.VoteModified) -> some View {
        let text: LocalizedStringKey = modified.isDenied ? "Denied" : "Restored"
        HStack(spacing: 4) {
            Text(text, bundle: .module)
            
            HStack(spacing: 4) {
                Text(formatDate(modified.modifiedAt))
                
                Text(verbatim: "· \(modified.userName)")
            }
        }
        .font(.caption)
        .foregroundStyle((modified.isDenied ? Color(.Main.yellow) : tintColor))
        .padding(.vertical, 2)
        .padding(.horizontal, 6)
        .background(
            Color(modified.isDenied ? .Main.yellowAlpha : .Main.primaryAlpha)
                .clipShape(RoundedRectangle(cornerRadius: isLiquidGlass ? 10 : 6))
        )
    }
    
    // MARK: - Empty Reputation
    
    @ViewBuilder
    private func EmptyReputation(isHistory: Bool) -> some View {
        VStack(spacing: 0) {
            Image(systemSymbol: .plusminus)
                .font(.title)
                .foregroundStyle(tintColor)
                .frame(width: 48, height: 48)
                .padding(.bottom, 8)
            
            Text("No reputation history", bundle: .module)
                .font(.title3)
                .bold()
                .foregroundStyle(Color(.Labels.primary))
                .padding(.bottom, 6)
            
            Text(getEmptyReputationDescription(), bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(.Labels.teritary))
                .frame(maxWidth: UIScreen.main.bounds.width * 0.7)
                .padding(.horizontal, 55)
        }
    }
    
    private func getEmptyReputationDescription() -> LocalizedStringKey {
        switch store.pickerSection {
        case .history:
            return "Help other users on the forum and get reputation"
        case .votes:
            return store.isOwnVotes
            ? "Change the reputation of users on the forum for their actions"
            : "This user has not changed anyone's reputation yet"
        }
    }
    
    // MARK: - Menu Buttons
    
    @ViewBuilder
    private func MenuButtons(vote: ReputationVote) -> some View {
        WithPerceptionTracking {
            ContextButton(
                text: LocalizedStringResource("Profile", bundle: .module),
                symbol: .personCropCircle,
                action: { send(.contextVoteMenu(.goToAuthor(vote.authorId))) }
            )
        
            let hasFullModerationPermissions = store.userSessionInfo?.group == .admin
                || store.userSessionInfo?.group == .supermoderator
                || store.userSessionInfo?.group == .moderator
            if vote.toId == store.userSession?.userId || hasFullModerationPermissions {
                ContextButton(
                    text: LocalizedStringResource("Complain", bundle: .module),
                    symbol: .exclamationmarkTriangle,
                    action: { send(.contextVoteMenu(.report(vote.id))) }
                )
            }
            
            if store.isUserSessionHasModerationGroup {
                Section {
                    let isDenied = if let modified = vote.modified { modified.isDenied } else { false }
                    Button(role: isDenied ? .cancel : .destructive) {
                        send(.contextVoteMenu(.modify(vote.id, isDenied ? .restore : .delete)))
                    } label: {
                        HStack {
                            Text(isDenied ? "Restore" : "Delete", bundle: .module)
                            Image(systemSymbol: isDenied ? .clockArrowCirclepath : .trash)
                        }
                    }
                    .tint(isDenied ? .primary : .red)
                    
                    if !isDenied, vote.authorId != store.userSession?.userId {
                        Button(role: .destructive) {
                            send(.contextVoteMenu(.punish(vote.id, vote.authorId)))
                        } label: {
                            HStack {
                                Text("and Punish", bundle: .module)
                                Image(systemSymbol: .ellipsis)
                            }
                        }
                        .tint(.red)
                    }
                }
            }
        }
    }
    
    // MARK: - format Date
    
    private func formatDate(_ date: Date) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "d MMMM yyyy · HH:mm"
        return dateFormatter.string(from: date)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ReputationScreen(
            store: Store(
                initialState: ReputationFeature.State(userId: 0)
            ) {
                ReputationFeature()
            } withDependencies: {
                $0.apiClient.getReputationVotes = { _ in
                    try? await Task.sleep(for: .seconds(1))
                    return .mock
                }
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

#Preview("Empty") {
    NavigationStack {
        ReputationScreen(
            store: Store(
                initialState: ReputationFeature.State(userId: 0)
            ) {
                ReputationFeature()
            } withDependencies: {
                $0.apiClient.getReputationVotes = { _ in
                    return ReputationVotes(votes: [], votesCount: 0)
                }
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}


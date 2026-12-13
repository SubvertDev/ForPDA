//
//  ProfileScreen.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 02.08.2024.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import SkeletonUI
import NukeUI
import SharedUI
import SFSafeSymbols
import Models
import RichTextKit
import ParsingClient
import BBBuilder
import FormFeature
import ReputationChangeFeature
import CreateChatFeature
import UserPunishmentFeature
import TopicBuilder

@ViewAction(for: ProfileFeature.self)
public struct ProfileScreen: View {
    
    // MARK: - Profile properties
    
    @Perception.Bindable public var store: StoreOf<ProfileFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    public enum PickerSelection {
        case general, statistics, achievements, curation, logging
    }
    @State private var pickerSelection: PickerSelection = .general
    
    // MARK: - Init
    
    public init(store: StoreOf<ProfileFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                if let user = store.user {
                    List {
                        Header(user: user)
                        SegmentPicker(user: user)
                        
                        switch pickerSelection {
                        case .general:
                            GeneralSegment(user: user)
                            
                        case .statistics:
                            StatisticsSegment(user: user)
                            
                        case .achievements:
                            AchievementsSegment(user: user)
                            
                        case .curation:
                            CurationSegment(user.curatedTopics)
                            
                        case .logging:
                            LoggingSegment(user: user)
                        }
                    }
                    ._listSectionSpacing(28)
                    .scrollContentBackground(.hidden)
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .navigationTitle(Text("Profile", bundle: .module))
            ._toolbarTitleDisplayMode(.inline)
            .modifier(NavigationModifier(store: store))
            .toolbar {
                if store.shouldShowOpenChatButton {
                    ToolbarItem {
                        ContextButton(
                            text: LocalizedStringResource("Show chats", bundle: .module),
                            symbol: .bubbleLeft
                        ) {
                            send(.chatButtonTapped)
                        }
                        .tint(tintColor)
                        ._glassProminentButtonStyle()
                    }
                }
                
                if #available(iOS 26, *) {
                    ToolbarSpacer()
                }
                
                if store.shouldShowToolbarButtons || store.isUserSessionHasModerationGroup {
                    ToolbarItem {
                        OptionsMenu()
                    }
                }
            }
            .onAppear {
                send(.onAppear)
            }
        }
    }
    
    // MARK: - Toolbar Options Menu
    
    @ViewBuilder
    private func OptionsMenu() -> some View {
        WithPerceptionTracking {
            Menu {
                let canEditProfile = store.userSessionGroup == .admin
                || store.userSessionGroup == .supermoderator
                || store.userSessionGroup == .moderator
                if store.shouldShowToolbarButtons || canEditProfile {
                    ContextButton(
                        text: LocalizedStringResource("Edit profile", bundle: .module),
                        symbol: .squareAndPencil
                    ) {
                        send(.contextMenu(.edit))
                    }
                }
                
                if store.isUserSessionHasModerationGroup, !store.shouldShowToolbarButtons {
                    ContextButton(
                        text: LocalizedStringResource("Add notice", bundle: .module),
                        symbol: .noteTextBadgePlus
                    ) {
                        send(.contextMenu(.addNotice))
                    }
                    
                    ContextButton(
                        text: LocalizedStringResource("Change reputation", bundle: .module),
                        symbol: .arrowUpArrowDown
                    ) {
                        send(.contextMenu(.changeReputation))
                    }
                    
                    if !store.shouldShowToolbarButtons {
                        Section {
                            if store.isPunishmentCancelable {
                                ContextButton(
                                    text: LocalizedStringResource("Cancel punishment", bundle: .module),
                                    symbol: .personCropCircleBadgeCheckmark
                                ) {
                                    send(.contextMenu(.cancelPunishment))
                                }
                            }
                            
                            Button(role: .destructive) {
                                send(.contextMenu(.punish))
                            } label: {
                                HStack {
                                    Text("Punish", bundle: .module)
                                    Image(systemSymbol: .personCropCircleBadgeExclamationmark)
                                }
                            }
                            .tint(.red)
                        }
                    }
                }
            } label: {
                Image(systemSymbol: .ellipsisCircle)
            }
        }
    }
    
    // MARK: - Profile Header
    
    @ViewBuilder
    private func Header(user: User) -> some View {
        VStack(alignment: .center, spacing: 0) {
            HStack {
                LazyImage(url: user.imageUrl) { state in
                    Group {
                        AvatarImage(state) {
                            Color(.systemBackground)
                        }
                    }
                    .skeleton(with: state.isLoading, shape: .circle)
                }
                .frame(width: 56, height: 56)
                .clipShape(Circle())
                
                VStack(alignment: .leading) {
                    Text(user.nickname)
                        .font(.headline)
                        .foregroundStyle(Color(.Labels.primary))
                    
                    if !user.lastSeenDate.isOnlineHidden() {
                        Text(user.lastSeenDate.formattedOnlineDate(), bundle: .module)
                            .font(.footnote)
                            .foregroundStyle(user.lastSeenDate.isUserOnline() ? Color(.Main.green) : Color(.Labels.teritary))
                    }
                }
            }
            .padding(.bottom, 10)
            
            WithPerceptionTracking {
                if !store.signature.isEmpty {
                    VStack {
                        AttributedContent(store.signature, deeplink: .signature)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(
                        backgroundColors.tertiary
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
    
    // MARK: - Segment Picker
    
    @ViewBuilder
    private func SegmentPicker(user: User) -> some View {
        Picker(String(""), selection: $pickerSelection) {
            var useIcon: Bool {
                var c = 0
                if !user.warningLogs.isEmpty   { c += 1 }
                if !user.achievements.isEmpty  { c += 1 }
                if !user.curatedTopics.isEmpty { c += 1 }
                return c >= 2
            }
            
            SegmentLabel("General", .house, useIcon)
                .tag(PickerSelection.general)
            
            SegmentLabel("Statistics", .chartBar, useIcon)
                .tag(PickerSelection.statistics)
            
            if !user.achievements.isEmpty {
                SegmentLabel("Achievements", .trophy, useIcon)
                    .tag(PickerSelection.achievements)
            }
            
            if !user.curatedTopics.isEmpty {
                SegmentLabel("Curation", .eyeglasses, useIcon)
                    .tag(PickerSelection.curation)
            }
            
            if !user.warningLogs.isEmpty {
                SegmentLabel("Logging", .serverRack, useIcon)
                    .tag(PickerSelection.logging)
            }
        }
        .pickerStyle(.segmented)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
    }
    
    @ViewBuilder
    private func SegmentLabel(_ text: LocalizedStringKey, _ icon: SFSymbol, _ useIcon: Bool) -> some View {
        if useIcon {
            Image(systemSymbol: icon)
        } else {
            Text(text, bundle: .module)
        }
    }
    
    // MARK: - General Segment
    
    @ViewBuilder
    private func GeneralSegment(user: User) -> some View {
        WithPerceptionTracking {
            GroupsSection(user: user)
            if user.canModerate {
                RestrictionsSection(user: user)
            }
            PersonalSection(user: user)
            if !store.aboutMe.isEmpty {
                AboutSection(user: user)
            }
            if !user.devDBdevices.isEmpty {
                DevicesSection(devices: user.devDBdevices)
            }
        }
    }
    
    // MARK: - Groups Section
    
    @ViewBuilder
    private func GroupsSection(user: User) -> some View {
        Section {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    VStack(spacing: 2) {
                        Text("Group", bundle: .module)
                            .font(.footnote)
                            .foregroundStyle(Color(.Labels.teritary))
                        Text(user.group.title)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(dynamicTuple: user.group.hexColor))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(12)
                    .background(
                        backgroundColors.tertiary
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    )
                    
                    if let status = user.statusAttributed {
                        VStack(spacing: 2) {
                            Text("Status", bundle: .module)
                                .font(.footnote)
                                .foregroundStyle(Color(.Labels.teritary))
                            
                            RichText(text: status, configuration: {
                                ($0 as? UITextView)?.backgroundColor = .clear
                                ($0 as? UITextView)?.textAlignment = .center
                                ($0 as? UITextView)?.isEditable = false
                                ($0 as? UITextView)?.isScrollEnabled = false
                            })
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(12)
                        .background(
                            backgroundColors.tertiary
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        )
                    }
                }
                
                InformationRow(
                    title: "Registration date",
                    content: user.registrationDate.formatted(date: .numeric, time: .omitted),
                    type: .horizontal
                )
                
                if user.canModerate || (store.shouldShowToolbarButtons && user.warningLevel != -1) {
                    let warningLevel = user.warningLevel != -1 ? 20 * user.warningLevel : 0
                    InformationRow(title: "Warning level", content: "\(warningLevel)%", type: .horizontal)
                }
                
                if user.canModerate {
                    InformationRow(title: "Registration IP", content: user.registrationIP, type: .horizontal)
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
    }
    
    // MARK: - Restrictions Section
    
    @ViewBuilder
    private func RestrictionsSection(user: User) -> some View {
        Section {
            let premoderation = switch user.premoderation {
            case .always:
                LocalizedStringKey("always")
            case .until(let date):
                LocalizedStringKey("until \(date.formatted())")
            case .none:
                LocalizedStringKey("no")
            }
            Row(title: "Premoderation", type: .localizedDescription(premoderation))
            
            let readOnlyUntil: LocalizedStringKey = if let date = user.readOnlyUntil {
                LocalizedStringKey("until \(date.formatted())")
            } else {
                LocalizedStringKey("no")
            }
            Row(title: "Readonly", type: .localizedDescription(readOnlyUntil))
            
            let banReason = switch user.banReason {
            case .lastChanse:
                LocalizedStringKey("last chance")
            case .permanent:
                LocalizedStringKey("permanent")
            case .securityBlock:
                LocalizedStringKey("security block")
            case .none:
                LocalizedStringKey("no")
            }
            Row(title: "Ban", type: .localizedDescription(banReason))
        } header: {
            SectionHeader(title: "Restrictions")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Personal Section
    
    @ViewBuilder
    private func PersonalSection(user: User) -> some View {
        Section {
            if let email = user.email {
                Row(title: "Email", type: .description(email))
            }
            if let birthdate = user.birthdate {
                // TODO: Format
                Row(title: "Birthdate", type: .description(birthdate))
            }
            if let gender = user.gender, gender != .unknown {
                Row(title: "Gender", type: .localizedDescription(gender.title))
            }
            if let city = user.city {
                Row(title: "City", type: .description(city))
            }
            if let userTime = user.userTimeFormatted {
                // TODO: Format
                Row(title: "User time", type: .description(String(userTime)))
            }
        } header: {
            SectionHeader(title: "Personal info")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - About Section
    
    @ViewBuilder
    private func AboutSection(user: User) -> some View {
        Section {
            WithPerceptionTracking {
                VStack {
                    AttributedContent(store.aboutMe, deeplink: .about)
                }
                .padding(16)
            }
        } header: {
            SectionHeader(title: "About me")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Devices Section
    
    @ViewBuilder
    private func DevicesSection(devices: [User.Device]) -> some View {
        Section {
            ForEach(devices) { device in
                Row(title: LocalizedStringKey(device.name), type: .navigation(.indicator(device.main))) {
                    send(.deviceButtonTapped(device.id))
                }
            }
        } header: {
            SectionHeader(title: "Devices List")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Statistics Segment
    
    @ViewBuilder
    private func StatisticsSegment(user: User) -> some View {
        SiteStatisticsSection(user: user)
        ForumStatisticsSection(user: user)
    }
    
    // MARK: - Site Statistics Section
    
    @ViewBuilder
    private func SiteStatisticsSection(user: User) -> some View {
        Section {
            Row(title: "Karma", type: .description(String(user.karma)))
            Row(title: "Posts", type: .description(String(user.posts)))
            Row(title: "Comments", type: .description(String(user.comments)))
        } header: {
            SectionHeader(title: "Site statistics")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Forum Statistics Section
    
    @ViewBuilder
    private func ForumStatisticsSection(user: User) -> some View {
        Section {
            Row(title: "Reputation", type: .navigationDescription(String(user.reputation))) {
                send(.reputationButtonTapped)
            }
            Row(title: "Topics", type: .navigationDescription(String(user.topics))) {
                send(.searchTopicsButtonTapped)
            }
            Row(title: "Replies", type: .navigationDescription(String(user.replies))) {
                send(.searchRepliesButtonTapped)
            }
        } header: {
            SectionHeader(title: "Forum statistics")
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Achievements Segment
    
    @ViewBuilder
    private func AchievementsSegment(user: User) -> some View {
        ForEach(user.achievements) { achievement in
            AchievementsSection(achievement: achievement)
        }
    }
    
    @ViewBuilder
    private func AchievementsSection(achievement: User.Achievement) -> some View {
        Section {
            Button {
                send(.deeplinkTapped(achievement.forumUrl, .achievement))
            } label: {
                HStack(spacing: 0) {
                    HStack {
                        LazyImage(url: achievement.imageUrl) { state in
                            Group {
                                if let image = state.image {
                                    image.resizable().scaledToFill()
                                } else {
                                    backgroundColors.tertiary
                                }
                            }
                            .skeleton(with: state.isLoading, shape: .circle)
                        }
                        .frame(width: UIScreen.main.bounds.width / 5,
                               height: UIScreen.main.bounds.width / 5)
                        .padding(.trailing, 12)
                        .overlay(alignment: .bottomTrailing) {
                            if achievement.count > 1 {
                                Text(String("\(achievement.count)"))
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .padding(6)
                                    .background(tintColor)
                                    .clipShape(Circle())
                            }
                        }
                    }
                    
                    VStack(spacing: 8) {
                        Text(achievement.name)
                            .font(.headline)
                            .foregroundStyle(Color(.Labels.secondary))
                        
                        if !achievement.description.isEmpty {
                            Text(achievement.description)
                                .font(.footnote)
                                .foregroundStyle(Color(.Labels.teritary))
                        }
                        
                        Text(achievement.presentationDate.formatted(date: .numeric, time: .omitted))
                            .font(.footnote)
                            .foregroundStyle(Color(.Labels.teritary))
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .padding(.horizontal, 16)
                .background(
                    backgroundColors.tertiary
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                )
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
    }
    
    // MARK: - Curation Segment
    
    @ViewBuilder
    private func CurationSegment(_ topics: [User.CuratedTopic]) -> some View {
        Section {
            ForEach(topics) { topic in
                Row(title: LocalizedStringKey(topic.name), type: .basicNavigation) {
                    send(.curatedTopicButtonTapped(topic.id))
                }
            }
        }
        .listRowBackground(backgroundColors.tertiary)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Logging Segment
    
    @ViewBuilder
    private func LoggingSegment(user: User) -> some View {
        if user.canModerate {
            Section {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        InformationRow(title: "Registration IP", content: user.registrationIP, type: .vertical)
                        
                        InformationRow(title: "Session IP", content: user.sessionIP, type: .vertical)
                    }
                    
                    if !user.previousNicknames.isEmpty {
                        InformationRow(title: "Previous nicknames", content: user.previousNicknames, type: .vertical)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
            .listRowBackground(Color(.clear))
        }
        
        Section {
            ForEach(user.warningLogs) { warning in
                WarningLogView(
                    warningLog: warning,
                    deeplinkTapped: { url in
                        send(.deeplinkTapped(url, .warningLog))
                    }
                )
                .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
            }
            .listRowSeparator(.visible)
        }
        .listRowBackground(Color(.clear))
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }
    
    // MARK: - Navigation

    private struct NavigationModifier: ViewModifier {
        @Perception.Bindable var store: StoreOf<ProfileFeature>

        func body(content: Content) -> some View {
            WithPerceptionTracking {
                let destination = $store.scope(\.$destination, action: \.destination)

                let covers = content
                    .fullScreenCover(item: destination.editProfile) { store in
                        NavigationStack {
                            EditScreen(store: store)
                                .tracking(for: EditScreen.self, fullDisplay: .onAppear)
                        }
                    }
                    .fullScreenCover(item: destination.note) { store in
                        NavigationStack {
                            FormScreen(store: store)
                                .tracking(for: FormScreen.self)
                        }
                    }
                    .fullScreenCover(item: destination.punish) { store in
                        NavigationStack {
                            UserPunishmentScreen(store: store)
                                .tracking(for: UserPunishmentScreen.self)
                        }
                    }

                covers
                    .fittedSheet(
                        item: destination.changeReputation,
                        embedIntoNavStack: true
                    ) { store in
                        ReputationChangeView(store: store)
                            .tracking(for: ReputationChangeView.self, fullDisplay: .onAppear)
                    }
                    .sheet(item: destination.createChat) { store in
                        NavigationStack {
                            CreateChatScreen(store: store)
                                .tracking(for: CreateChatScreen.self, fullDisplay: .onAppear)
                        }
                    }
                    .alert(
                        item: $store.destination.cancelPunishment,
                        title: { _ in Text("Enter the reason for cancellation", bundle: .module) }
                    ) {
                        CancelPunishmentAlert()
                    }
            }
        }

        @ViewBuilder
        private func CancelPunishmentAlert() -> some View {
            WithPerceptionTracking {
                TextField(String(localized: "Input reason...", bundle: .module), text: $store.cancelPunishmentReason)

                Button(LocalizedStringResource("Cancel", bundle: .module)) { }

                Button(LocalizedStringResource("Send", bundle: .module)) {
                    store.send(.view(.cancelPunishmentButtonTapped))
                }
                .disabled(store.cancelPunishmentReason.isEmpty)
            }
        }
    }

    // MARK: - Section Header
    
    @ViewBuilder
    private func SectionHeader(title: LocalizedStringKey) -> some View {
        Text(title, bundle: .module)
            .font(.subheadline)
            .foregroundStyle(Color(.Labels.teritary))
            .textCase(nil)
            .offset(x: 16)
            .padding(.bottom, 4)
    }
    
    // MARK: - Row
    
    enum RowType {
        case basic
        case basicNavigation
        case description(String)
        case navigation(NavigationRowType)
        case navigationDescription(String)
        case localizedDescription(LocalizedStringKey)
        
        enum NavigationRowType {
            case badge(Int)
            case indicator(Bool)
        }
    }
    
    @ViewBuilder
    private func Row(symbol: SFSymbol? = nil, title: LocalizedStringKey, type: RowType, action: @escaping () -> Void = {}) -> some View {
        HStack(spacing: 0) { // Hacky HStack to enable tap animations
            Button {
                action()
            } label: {
                HStack(spacing: 0) {
                    if let symbol {
                        Image(systemSymbol: symbol)
                            .font(.title2)
                            .foregroundStyle(tintColor)
                            .frame(width: 36)
                            .padding(.trailing, 12)
                    }
                    
                    Text(title, bundle: .module)
                        .font(.body)
                        .foregroundStyle(Color(.Labels.primary))
                    
                    Spacer(minLength: 8)
                    
                    switch type {
                    case .basic:
                        EmptyView()
                        
                    case .basicNavigation:
                        Image(systemSymbol: .chevronRight)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(.Labels.quintuple))
                        
                    case let .description(text):
                        Text(text)
                            .font(.body)
                            .foregroundStyle(Color(.Labels.teritary))
                        
                    case let .localizedDescription(text):
                        Text(text, bundle: .module)
                            .font(.body)
                            .foregroundStyle(Color(.Labels.teritary))
                        
                    case let .navigation(type):
                        switch type {
                        case .badge(let badgeCount):
                            if badgeCount > 0 {
                                EmptyView()
                                    .badge(badgeCount)
                                    ._badgeProminence(.increased)
                            }
                            
                        case .indicator(let show):
                            if show {
                                Circle()
                                    .font(.title2)
                                    .foregroundStyle(tintColor)
                                    .frame(width: 8)
                                    .padding(.trailing, 12)
                            }
                        }
                        
                        Image(systemSymbol: .chevronRight)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(.Labels.quintuple))
                        
                    case let .navigationDescription(text):
                        Text(text)
                            .font(.body)
                            .foregroundStyle(Color(.Labels.teritary))
                            .padding(.trailing, 16)
                        
                        Image(systemSymbol: .chevronRight)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(tintColor)
                    }
                }
                .contentShape(Rectangle())
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .buttonStyle(.plain)
        .frame(height: 60)
    }
    
    // MARK: - Information Row
    
    enum InformationRowType {
        case horizontal
        case vertical
    }
    
    @ViewBuilder
    private func InformationRow(title: LocalizedStringKey, content: String, type: InformationRowType) -> some View {
        Group {
            switch type {
            case .horizontal:
                HStack {
                    Text(title, bundle: .module)
                        .font(.body)
                        .foregroundStyle(Color(.Labels.primary))
                    
                    Spacer()
                    
                    Text(verbatim: content)
                        .font(.body)
                        .foregroundStyle(Color(.Labels.teritary))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 19)
                
            case .vertical:
                VStack(spacing: 2) {
                    Text(title, bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(Color(.Labels.teritary))
                    
                    Text(verbatim: content)
                        .font(.body)
                        .foregroundStyle(Color(.Labels.primary))
                }
                .frame(maxWidth: .infinity)
                .padding(12)
            }
        }
        .background(
            backgroundColors.tertiary
                .clipShape(RoundedRectangle(cornerRadius: 10))
        )
    }
    
    // MARK: - Attributed Content
    
    @ViewBuilder
    private func AttributedContent(_ content: [UITopicType], deeplink: ProfileDeeplinkType) -> some View {
        ForEach(content, id: \.self) { type in
            WithPerceptionTracking {
                TopicView(type: type, userSession: nil) { url in
                    send(.deeplinkTapped(url, deeplink))
                }
            }
        }
    }
}

// MARK: - Extensions

private extension Date {
    
    func isOnlineHidden() -> Bool {
        return timeIntervalSince1970 == 0
    }
    
    func isUserOnline() -> Bool {
        return Date().timeIntervalSince1970 - timeIntervalSince1970 < 900
    }
    
    func formattedOnlineDate() -> LocalizedStringKey {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let formattedTime = formatter.string(from: self)

        if isUserOnline() {
            return LocalizedStringKey("Online")
        } else if Calendar.current.isDateInToday(self) {
            return LocalizedStringKey("Last seen at \(formattedTime)")
        } else if Calendar.current.isDateInYesterday(self) {
            return LocalizedStringKey("Last seen yesterday at \(formattedTime)")
        }
        
        formatter.dateFormat = "dd.MM.yy, HH:mm"
        return LocalizedStringKey("Last seen \(formatter.string(from: self))")
    }
}

extension User {
    var statusAttributed: NSAttributedString? {
        guard let status, !status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return BBRenderer().render(text: status)
    }
}

// MARK: - Previews

#Preview {
    @Shared(.userSession) var userSession = .mock
    NavigationStack {
        ProfileScreen(
            store: Store(
                initialState: ProfileFeature.State(
                    userId: 0
                )
            ) {
                ProfileFeature()
            } withDependencies: {
                $0.apiClient = .previewValue
                $0.apiClient.getUser = { @Sendable _, _ in
                    return AsyncThrowingStream { continuation in
                        Task {
                            continuation.yield(User.mock)
                            try? await Task.sleep(for: .seconds(0.1))
                            continuation.yield(User.mock)
                        }
                    }
                }
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
}

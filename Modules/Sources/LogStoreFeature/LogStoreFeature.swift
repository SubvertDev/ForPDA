//
//  LogStoreFeature.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 18.09.2025.
//

import SwiftUI
import AnalyticsClient
import ComposableArchitecture
import OSLog
import NotificationsClient
import Models

@Reducer
public struct LogStoreFeature: Reducer, Sendable {
    
    public init() {}
    
    public struct Log: Identifiable, Hashable {
        public let id = UUID()
        let message: String
        let date: Date
        let category: String
    }
    
    @ObservableState
    public struct State: Equatable {
        @Shared(.appStorage("showConnectionState"))
        var showConnectionState = false
        
        var logs: [Log] = []
        var isLoading = true
        public init() {}
    }
    
    public enum Action: ViewAction {
        public enum View {
            case onAppear
            case closeButtonTapped
            case openTopic(id: Int)
            case openArticle(id: Int)
            case sendTopicNotificationButtonTapped
            case showConnectionStateButtonTapped
        }
        case view(View)
        
        public enum Internal {
            case loaded([Log])
        }
        case `internal`(Internal)
    }
    
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.dismiss) private var dismiss
    @Dependency(\.notificationsClient) private var notificationsClient
    
    public var body: some Reducer<State, Action> {
        Reduce<State, Action> { state, action in
            switch action {
            case .view(.onAppear):
                state.isLoading = true
                return .run { send in
                    do {
                        let formatter = DateFormatter()
                        formatter.dateFormat = "HH:mm:ss.SSS"
                        
                        let store = try OSLogStore(scope: .currentProcessIdentifier)
                        let position = store.position(timeIntervalSinceLatestBoot: 1)
                        
                        let logs = try store
                            .getEntries(at: position)
                            .compactMap { $0 as? OSLogEntryLog }
                            // .filter { $0.subsystem == "pdapi" || $0.category == "App" }
                            .filter { $0.subsystem == "com.subvert.forpda" }
                            .sorted(by: { $0.date < $1.date })
                            // .map { "[\(formatter.string(from: $0.date))] \($0.composedMessage)" }
                            .map { Log(message: $0.composedMessage, date: $0.date, category: $0.category) }
                        
                        await send(.internal(.loaded(logs)))
                    } catch {
                        await send(.internal(.loaded([])))
                    }
                }
                
            case .view(.closeButtonTapped):
                return .run { _ in await dismiss() }

            case .view(.openTopic), .view(.openArticle):
                return .none

            case .view(.sendTopicNotificationButtonTapped):
                return .run { _ in
                    let topicId = 1_104_159
                    let timestamp = Int(Date().timeIntervalSince1970 * 1_000)
                    let unread = Unread(
                        date: .now,
                        qmsUnreadCount: 0,
                        favoritesUnreadCount: 1,
                        mentionsUnreadCount: 0,
                        items: [
                            PDANotificationDomain
                                .newPost(
                                    PDANotificationDomain.NewPost.make(
                                        topicID: topicId,
                                        topicTitle: "Test topic \(topicId)",
                                        lastPostDate: timestamp.asDate()
                                    )
                                )
                        ].map { $0.toRaw() }
                    )
                    await notificationsClient.showUnreadNotifications(unread)
                }
                
            case .view(.showConnectionStateButtonTapped):
                state.$showConnectionState.withLock { $0 = !$0 }
                return .none
                
            case let .internal(.loaded(logs)):
                state.logs = logs
                state.isLoading = false
                analyticsClient.reportFullyDisplayed()
            }
            return .none
        }
    }
}

@ViewAction(for: LogStoreFeature.self)
public struct LogStoreScreen: View {
    
    public let store: StoreOf<LogStoreFeature>
    
    public init(store: StoreOf<LogStoreFeature>) {
        self.store = store
    }
    
    public var body: some View {
        WithPerceptionTracking {
            VStack {
                IDEntryRow(title: "Topic ID") { id in
                    send(.openTopic(id: id))
                }
                IDEntryRow(title: "Article ID") { id in
                    send(.openArticle(id: id))
                }

                Button(String("Notify 1104159")) {
                    send(.sendTopicNotificationButtonTapped)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 16)
                
                Button(String("Show connection state (\(store.showConnectionState))")) {
                    send(.showConnectionStateButtonTapped)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                ScrollView(.vertical) {
                    ForEach(store.logs) { log in
                        VStack(spacing: 2) {
                            Text(verbatim: "[\(log.date.formatted())] \(log.category)")
                                .font(.subheadline)
                                .foregroundStyle(.black.opacity(0.5))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            
                            Text(log.message)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.bottom, 4)
                    }
                }
            }
            .navigationTitle(Text(verbatim: "Logs"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { send(.closeButtonTapped) }
                }
            }
            .background {
                if store.isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                }
            }
            .onAppear {
                send(.onAppear)
            }
        }
    }
}

private struct IDEntryRow: View {
    let title: String
    let open: (Int) -> Void
    @State private var text = ""

    private var validID: Int? {
        guard let id = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), id > 0 else {
            return nil
        }
        return id
    }

    var body: some View {
        HStack {
            TextField(title, text: $text)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .onSubmit { submit() }

            Button("GO", action: submit)
                .buttonStyle(.borderedProminent)
                .disabled(validID == nil)
        }
        .padding(.horizontal)
    }

    private func submit() {
        guard let validID else { return }
        open(validID)
    }
}

#Preview {
    NavigationStack {
        LogStoreScreen(store: .init(initialState: LogStoreFeature.State()) { LogStoreFeature() })
    }
}

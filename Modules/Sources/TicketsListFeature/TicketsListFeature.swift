//
//  TicketsListFeature.swift
//  ForPDA
//
//  Created by Xialtal on 8.05.26.
//

import Foundation
import AnalyticsClient
import ComposableArchitecture
import TicketClient
import Models
import PersistenceKeys
import PageNavigationFeature
import ToastClient
import PasteboardClient
import CacheClient
import TicketStatusHistoryFeature

@Reducer
public struct TicketsListFeature: Reducer, Sendable {
    
    public init() {}
    
    // MARK: - Localizations
    
    private enum Localization {
        static let linkCopied = LocalizedStringResource("Link copied", bundle: .module)
        static let handlerChanged = LocalizedStringResource("The ticket's handler has changed, please try again", bundle: .module)
        static let unableChangeStatus = LocalizedStringResource("Unable to change ticket status", bundle: .module)
        static let statusChanged = LocalizedStringResource("Ticket status changed", bundle: .module)
    }
    
    // MARK: - Destinations
    
    @Reducer
    public enum Destination {
        case statusHistory(TicketStatusHistoryFeature)
        
        @CasePathable
        public enum Action {
            case statusHistory(TicketStatusHistoryFeature.Action)
        }
    }
    
    // MARK: - State
    
    @ObservableState
    public struct State: Equatable {
        @Shared(.appSettings) var appSettings: AppSettings
        @Shared(.userSession) var userSession: UserSession?
        
        @Presents public var destination: Destination.State?
        
        var userSessionNickname: String?
        public var pageNavigation = PageNavigationFeature.State(type: .tickets)
        
        public let type: TicketsListType
        public let initialOffset: Int
        
        var tickets: IdentifiedArrayOf<TicketsList.TicketSimplified> = []
        
        var isLoading = false
        var isRefreshing = false
        var isFirstAppear = false
        
        public init(
            type: TicketsListType,
            initialOffset: Int = 0
        ) {
            self.type = type
            self.initialOffset = initialOffset
        }
    }
    
    // MARK: - Action
    
    public enum Action: ViewAction, BindableAction {
        case binding(BindingAction<State>)
        case destination(PresentationAction<Destination.Action>)
        case pageNavigation(PageNavigationFeature.Action)
        
        case view(View)
        public enum View {
            case onFirstAppear
            case onNextAppear
            case onRefresh
            case showOnlyMineChanged(Bool)
            case sortByForumsChanged(Bool)
            
            case ticketButtonTapped(Int)
            
            case contextMenu(TicketsListContextMenuAction)
            case contextTicketMenu(TicketContextMenuAction, Int)
        }
        
        case `internal`(Internal)
        public enum Internal {
            case refresh
            case initUserSessionNickname(String)
            case loadTickets(offset: Int)
            case ticketsResponse(Result<TicketsList, any Error>)
            case changeTicketStatusResponse(Result<(Int, TicketStatus, TicketStatusChangeResponse), any Error>)
        }
        
        case delegate(Delegate)
        public enum Delegate {
            case openUser(Int)
            case openTicket(Int)
        }
    }
    
    // MARK: - Dependencies
    
    @Dependency(\.analyticsClient) private var analyticsClient
    @Dependency(\.pasteboardClient) private var pasteboardClient
    @Dependency(\.ticketClient) private var ticketClient
    @Dependency(\.toastClient) private var toastClient
    @Dependency(\.cacheClient) private var cacheClient
    @Dependency(\.openURL) private var openURL
    
    // MARK: - Body
    
    public var body: some Reducer<State, Action> {
        BindingReducer()
        
        Scope(\.pageNavigation, action: \.pageNavigation) {
            PageNavigationFeature()
        }
        
        Reduce<State, Action> { state, action in
            switch action {
            case let .pageNavigation(.offsetChanged(to: newOffset)):
                state.isRefreshing = false
                return .send(.internal(.loadTickets(offset: newOffset)))
                
            case let .destination(.presented(.statusHistory(.delegate(.openUser(id))))):
                state.destination = nil
                return .send(.delegate(.openUser(id)))
                
            case .pageNavigation, .binding, .delegate, .destination:
                return .none
                
            case .view(.onFirstAppear):
                state.isFirstAppear = true
                return .run { [initialOffset = state.initialOffset, session = state.userSession] send in
                    if let session, let user = cacheClient.getUser(session.userId) {
                        await send(.internal(.initUserSessionNickname(user.nickname)))
                    }
                    await send(.internal(.loadTickets(offset: initialOffset)))
                }
                
            case .view(.onNextAppear):
                return .send(.internal(.refresh))
                
            case .view(.onRefresh):
                guard !state.isLoading else { return .none }
                return .send(.internal(.refresh))
                
            case let .view(.showOnlyMineChanged(isShowOnlyMine)):
                state.$appSettings.tickets.isShowOnlyMine.withLock {
                    $0 = isShowOnlyMine
                }
                return .send(.internal(.refresh))

            case let .view(.sortByForumsChanged(isSortByForums)):
                state.$appSettings.tickets.isSortByForums.withLock {
                    $0 = isSortByForums
                }
                return .send(.internal(.refresh))

            case let .view(.ticketButtonTapped(id)):
                return .send(.delegate(.openTicket(id)))
                
            case let .view(.contextMenu(action)):
                switch action {
                case .copyLink:
                    let type = switch state.type {
                    case .list: ""
                    case .forum(let id): "&filter=\(id)"
                    case .topic(let id): "&only-topic=\(id)"
                    }
                    let offset = state.pageNavigation.offset > 0 ? "&st=\(state.pageNavigation.offset)" : ""
                    pasteboardClient.copy("https://4pda.to/forum/index.php?act=ticket\(offset)\(type)")
                    return .run { _ in
                        await toastClient.showToast(ToastMessage(text: Localization.linkCopied, haptic: .success))
                    }
                }
                
            case let .view(.contextTicketMenu(action, ticketId)):
                switch action {
                case .changeStatus(let status, let handlerId):
                    return .run { send in
                        let response = try await ticketClient.changeTicketStatus(ticketId, handlerId, status)
                        await send(.internal(.changeTicketStatusResponse(.success((ticketId, status, response)))))
                    } catch: { error, send in
                        await send(.internal(.changeTicketStatusResponse(.failure(error))))
                    }
                    
                case .statusHistory:
                    state.destination = .statusHistory(TicketStatusHistoryFeature.State(ticketId: ticketId))
                    
                case .openAuthor(let authorId):
                    return .send(.delegate(.openUser(authorId)))
                    
                case .copyLink:
                    pasteboardClient.copy("https://4pda.to/forum/index.php?act=ticket&s=thread&t_id=\(ticketId)")
                    return .run { _ in
                        await toastClient.showToast(ToastMessage(text: Localization.linkCopied, haptic: .success))
                    }
                }
                return .none
                
            case let .internal(.initUserSessionNickname(name)):
                state.userSessionNickname = name
                return .none
                
            case .internal(.refresh):
                state.isRefreshing = true
                return .send(.internal(.loadTickets(offset: state.pageNavigation.offset)))
                
            case let .internal(.loadTickets(offset)):
                if !state.isRefreshing {
                    state.isLoading = true
                }
                let forId = switch state.type {
                case .list: 0
                case .topic(let id), .forum(let id): id
                }
                return .run { [
                    amount = state.appSettings.ticketsPerPage,
                    isForumTickets = state.type.isForumTickets,
                    ticketsSettings = state.appSettings.tickets
                ] send in
                    let request = TicketsListRequest(
                        forId: forId,
                        offset: offset,
                        amount: amount,
                        isForumTickets: isForumTickets,
                        isSortByForums: ticketsSettings.isSortByForums,
                        isShowOnlyMine: ticketsSettings.isShowOnlyMine
                    )
                    let respone = try await ticketClient.getTicketsList(request)
                    await send(.internal(.ticketsResponse(.success(respone))))
                } catch: { error, send in
                    await send(.internal(.ticketsResponse(.failure(error))))
                }
                
            case let .internal(.ticketsResponse(.success(response))):
                state.tickets = .init(uniqueElements: response.tickets)
                state.pageNavigation.count = response.availableCount
                state.isLoading = false
                analyticsClient.reportFullyDisplayed()
                state.isRefreshing = false
                if state.isFirstAppear {
                    state.isFirstAppear = false
                    return .send(.pageNavigation(.update(count: response.availableCount, offset: state.initialOffset)))
                }
                return .none
                
            case let .internal(.ticketsResponse(.failure(error))):
                print(error)
                state.isLoading = false
                analyticsClient.reportFullyDisplayed()
                state.isRefreshing = false
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }
                
            case let .internal(.changeTicketStatusResponse(.success((ticketId, status, .success)))):
                if let session = state.userSession, let handlerName = state.userSessionNickname {
                    let info: (Int, String, Date?) = switch status {
                    case .processed:    (session.userId, handlerName, Date.now)
                    case .processing:   (session.userId, handlerName, nil)
                    case .notProcessed: (0, "", nil)
                    }
                    state.tickets[id: ticketId]?.info.status = status
                    state.tickets[id: ticketId]?.info.handlerId = info.0
                    state.tickets[id: ticketId]?.info.handlerName = info.1
                    state.tickets[id: ticketId]?.info.processedAt = info.2
                }
                return .run { _ in
                    await toastClient.showToast(ToastMessage(text: Localization.statusChanged, haptic: .success))
                }
                           
            case let .internal(.changeTicketStatusResponse(.success((ticketId, _, .failure(reason))))):
                switch reason {
                case .handlerChanged(let id, let name):
                    state.tickets[id: ticketId]?.info.handlerId = id
                    state.tickets[id: ticketId]?.info.handlerName = name
                    return .run { _ in
                        await toastClient.showToast(ToastMessage(text: Localization.handlerChanged, isError: true, haptic: .error))
                    }
                    
                case .other:
                    return .run { _ in
                        await toastClient.showToast(ToastMessage(text: Localization.unableChangeStatus, isError: true, haptic: .error))
                    }
                }
                
            case let .internal(.changeTicketStatusResponse(.failure(error))):
                print(error)
                return .run { _ in
                    await toastClient.showToast(.whoopsSomethingWentWrong)
                }
            }
        }
        .ifLet(\.$destination, action: \.destination)
    }
}

extension TicketsListFeature.Destination.State: Equatable {}

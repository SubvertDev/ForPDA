import Foundation
import ComposableArchitecture
import APIClient
import Models
import PersistenceKeys

@Reducer
public struct BookmarksFeature: Sendable {
    public init() {}

    @ObservableState
    public struct State: Equatable {
        @Shared(.bookmarkShelf) var shelf
        @Shared(.userSession) var session
        var online: BookmarkService.Result?
        public init() {}
    }

    public enum Action {
        case open(URL)
        case refresh
        case finished(Int?, BookmarkService.Result)
        case note(UUID, String)
        case createFolder(String, UUID?)
        case move(UUID, UUID?)
        case removeFolder(UUID)
        case remove(UUID)
    }

    public var body: some Reducer<State, Action> {
        Reduce { state, action in
            let owner = state.session?.userId
            switch action {
            case .open: return .none
            case .refresh:
                state.online = nil
                return .run { send in
                    let success = await BookmarkService.shared.refresh()
                    await send(.finished(owner, success))
                }
            case let .finished(user, success):
                if owner == user { state.online = success }
                return .none
            case let .note(id, text):
                state.$shelf.withLock { $0.annotate(id, owner: owner, text: text) }
                return .send(.refresh)
            case let .createFolder(name, parent):
                state.$shelf.withLock { $0.createFolder(name, in: parent, owner: owner) }
                return .send(.refresh)
            case let .move(id, folder):
                state.$shelf.withLock { $0.move(id, to: folder, owner: owner) }
                return .send(.refresh)
            case let .removeFolder(id):
                state.$shelf.withLock { $0.removeFolder(id, owner: owner) }
                return .send(.refresh)
            case let .remove(id):
                state.$shelf.withLock { $0.remove(id, owner: owner) }
                return .send(.refresh)
            }
        }
    }
}

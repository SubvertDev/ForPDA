//
//  QMSScreen.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 17.11.2024.
//

import SwiftUI
import ComposableArchitecture
import SharedUI
import SFSafeSymbols
import UploadBoxFeature
import GalleryFeature

@ViewAction(for: QMSFeature.self)
public struct QMSScreen: View {

    // MARK: - Properties

    @Perception.Bindable public var store: StoreOf<QMSFeature>
    @Environment(\.backgroundColors) private var backgroundColors

    @State private var isAtBottom = true
    @State private var localScrollRequest = 0

    // MARK: - Init

    public init(store: StoreOf<QMSFeature>) {
        self.store = store
    }

    // MARK: - Body

    public var body: some View {
        WithPerceptionTracking {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    if store.chat != nil {
                        QMSChatCollectionView(
                            items: store.items,
                            hasMoreOlder: store.hasMoreOlderMessages,
                            scrollToBottomRequest: store.scrollToBottomRequest + localScrollRequest,
                            background: backgroundColors.primary,
                            onLoadOlder: { send(.loadMoreTriggered) },
                            onURL: { send(.urlTapped($0)) },
                            onImage: { send(.imageTapped($0)) },
                            onAtBottomChanged: { isAtBottom = $0 },
                            onRetry: { send(.retryMessageTapped($0)) },
                            onDiscard: { send(.discardMessageTapped($0)) }
                        )

                        if !isAtBottom {
                            ScrollToBottomButton()
                        }
                    } else {
                        PDALoader()
                            .frame(width: 24, height: 24)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }

                InputBar()
            }
            .background(backgroundColors.primary.ignoresSafeArea())
            .navigationTitle(store.title)
            ._toolbarTitleDisplayMode(.inline)
            .alert($store.scope(\.$alert, action: \.alert))
            .fullScreenCover(item: $store.gallery) { model in
                TabViewGallery(model: model)
            }
            .onAppear {
                send(.onAppear)
            }
        }
    }

    // MARK: - Scroll To Bottom

    private func ScrollToBottomButton() -> some View {
        Button {
            localScrollRequest += 1
        } label: {
            Image(systemSymbol: .chevronDown)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(.Theme.primary))
                .frame(width: 40, height: 40)
                .background(Color(.Background.quaternary), in: Circle())
        }
        .padding(12)
        .transition(.opacity)
    }

    // MARK: - Input

    private func InputBar() -> some View {
        VStack(spacing: 0) {
            if store.isAttachmentsShown {
                UploadBoxView(store: store.scope(state: \.upload, action: \.upload))
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    send(.attachButtonTapped)
                } label: {
                    Image(systemSymbol: .paperclip)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color(.Theme.primary))
                        .frame(width: 40, height: 40)
                        .overlay(alignment: .topTrailing) {
                            let count = store.upload.files.count
                            if count > 0 {
                                Text(count, format: .number)
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(4)
                                    .background(Color(.Theme.primary), in: Circle())
                            }
                        }
                }
                .accessibilityLabel(Text("Attach files", bundle: .module))
                
                TextField(
                    String(""),
                    text: $store.draftText,
                    prompt: Text("qms.textfield.placeholder", bundle: .module),
                    axis: .vertical
                )
                .lineLimit(1...6)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.Background.quaternary), in: .rect(cornerRadius: 20))
                
                Button {
                    send(.sendMessageButtonTapped)
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(.Theme.primary))
                        if store.upload.isAnyFileUploading {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemSymbol: .arrowUp)
                                .font(.body.weight(.bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .opacity(store.canSend || store.upload.isAnyFileUploading ? 1 : 0.5)
                }
                .disabled(!store.canSend)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .animation(.default, value: store.isAttachmentsShown)
        .animation(.default, value: store.upload.isAnyFileUploading)
    }
}

// MARK: - Previews

#Preview {
    @Shared(.userSession) var userSession
    $userSession.withLock { $0 = .init(userId: 1, token: "", isHidden: false) }

    return NavigationStack {
        QMSScreen(
            store: Store(
                initialState: QMSFeature.State(chatId: 0)
            ) {
                QMSFeature()
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
    .environment(\.locale, Locale(identifier: "en"))
}

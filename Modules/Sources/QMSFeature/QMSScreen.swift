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
import ExyteChat
import UploadBoxFeature
import BBPanelFeature

@ViewAction(for: QMSFeature.self)
public struct QMSScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<QMSFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    
    // MARK: - Init
    
    public init(store: StoreOf<QMSFeature>) {
        self.store = store
    }
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                if store.chat != nil {
                    ChatView(
                        messages: store.messages,
                        messageBuilder: { message, positionInGroup, positionInMessagesSection, _, _, _, _ in
                            QMSMessageRow(
                                message: message,
                                positionInGroup: positionInGroup,
                                positionInMessagesSection: positionInMessagesSection,
                                onUrlTap: { url in send(.urlTapped(url)) }
                            )
                        },
                        inputViewBuilder: { text, _, _, inputViewStyle, inputViewActionClosure, _ in
                            WithPerceptionTracking {
                                Group {
                                    switch inputViewStyle {
                                    case .message:
                                        InputView(text: text)
                                    case .signature:
                                        EmptyView()
                                    }
                                }
                            }
                        },
                        messageMenuAction: { (action: ChatAction, _, message) in
                            if case .copy = action {
                                UIPasteboard.general.string = message.text
                            }
                        },
                        localization: ChatLocalization(
                            inputPlaceholder: String(localized: "Type a message..."),
                            signatureText: String(localized: "Add signature..."),
                            cancelButtonText: String(localized: "Cancel"),
                            recentToggleText: String(localized: "Recents"),
                            waitingForNetwork: String(localized: "Waiting for network"),
                            recordingText: String(localized: "Recording..."),
                            replyToText: String(localized: "Reply to")
                        ),
                        didSendMessage: { message in
                            // send(.sendMessageButtonTapped(message))
                        }
                    )
                    .keyboardDismissMode(.interactive)
                    .enableLoadMore { _ in
                        await send(.loadMoreTriggered)
                    }
                    .linkPreviewsDisabled()
                    .setAvailableInputs([.text])
                    .chatTheme(
                        ChatTheme(
                            colors: ChatTheme
                                .Colors(
                                    mainBG: backgroundColors.primary,
                                    messageMyBG: Color(.Background.quaternary),
                                    messageMyText: Color(.Labels.primary),
                                    messageMyTimeText: Color(.systemGray),
                                    messageFriendBG: Color(.Background.quaternary),
                                    messageFriendText: Color(.Labels.primary),
                                    messageFriendTimeText: Color(.systemGray),
                                    statusGray: Color(.Theme.primary),
                                    sendButtonBackground: Color(.Theme.primary)
                                )
                        )
                    )
                    .environment(\.openURL, OpenURLAction(handler: { url in
                        send(.urlTapped(url))
                        return .handled
                    }))
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .navigationTitle(store.title)
            ._toolbarTitleDisplayMode(.inline)
            .alert($store.scope(\.$alert, action: \.alert))
            .onAppear {
                send(.onAppear)
            }
        }
    }
    
    private func InputView(text: Binding<String>) -> some View {
        VStack(spacing: 8) {
            if store.showBBPanel {
                BBPanelView(store: store.scope(\.bbPanel, action: \.bbPanel))
            }
            
            if store.showUploadBox {
                UploadBoxView(store: store.scope(\.upload, action: \.upload))
            }
            
            HStack(alignment: .bottom, spacing: 12) {
                #if DEBUG
                if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
                    Button(String("+")) { text.wrappedValue += "text" }
                        .buttonStyle(.borderedProminent)
                }
                #endif
                
                paperclipButton
                bbToggleButton
                
                SelectableTextView(
                    content: text,
                    selection: $store.textRange,
                    placeholder: LocalizedStringResource("qms.textfield.placeholder", bundle: .module),
                    maxHeight: 120
                )
                .padding()
                .background(Color(.Background.quaternary), in: .rect(cornerRadius: 16))
                
                sendButton(text: text)
            }
        }
        .padding()
        .animation(.default, value: store.isSending)
        .animation(.default, value: store.showUploadBox)
        .animation(.default, value: store.showBBPanel)
        .animation(.default, value: text.wrappedValue)
        .bind(text, to: $store.draftText)
    }
    
    private var bbToggleButton: some View {
        Button {
            send(.bbButtonTapped)
        } label: {
            Circle()
                .fill(Color(.Background.quaternary))
                .frame(width: 44, height: 44)
                .overlay {
                    Image(systemSymbol: .bold)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(store.showBBPanel ? Color(.Theme.primary) : Color(.systemGray))
                }
        }
        .accessibilityLabel(Text("qms.bbpanel", bundle: .module))
    }
    
    private var paperclipButton: some View {
        let hasFiles = !store.upload.files.isEmpty
        
        return Button {
            send(.paperclipButtonTapped)
        } label: {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color(.Background.quaternary))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemSymbol: .paperclip)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(store.showUploadBox || hasFiles ? Color(.Theme.primary) : Color(.systemGray))
                    }
                
                if hasFiles {
                    Text("\(store.upload.files.count)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(Color(.Theme.primary)))
                        .offset(x: 4, y: -4)
                }
            }
        }
        .accessibilityLabel(Text("qms.attach", bundle: .module))
    }
    
    private func sendButton(text: Binding<String>) -> some View {
        Button {
            send(.sendMessageButtonTapped(
                DraftMessage(text: text.wrappedValue, medias: [], giphyMedia: nil, recording: nil, replyMessage: nil, createdAt: .now)
            ))
        } label: {
            Circle()
                .tint(Color(.Theme.primary))
                .frame(width: 44, height: 44)
                .overlay {
                    if store.isSending {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                    } else {
                        Image(systemSymbol: .arrowUp)
                            .bold()
                            .tint(.white)
                    }
                }
        }
        .disabled(!canSend(text: text))
        .opacity(store.isSending || canSend(text: text) ? 1 : 0.4)
    }
    
    private func canSend(text: Binding<String>) -> Bool {
        let hasText = !text.wrappedValue.isEmpty
        let hasFiles = store.upload.files.contains { $0.serverId != nil }
        
        return !store.isSending && !store.upload.isAnyFileUploading && (hasText || hasFiles)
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
            } withDependencies: { _ in
                
            }
        )
    }
    .environment(\.tintColor, Color(.Theme.primary))
    .environment(\.locale, Locale(identifier: "en"))
}

#Preview("Error On Send") {
    @Shared(.userSession) var userSession
    $userSession.withLock { $0 = .init(userId: 1, token: "", isHidden: false) }
    
    return QMSScreen(
        store: Store(initialState: QMSFeature.State(chatId: 0)) {
            QMSFeature()
        } withDependencies: {
            $0.qmsClient = .errorOnSend
        }
    )
    .environment(\.tintColor, Color(.Theme.primary))
    .environment(\.locale, Locale(identifier: "en"))
}

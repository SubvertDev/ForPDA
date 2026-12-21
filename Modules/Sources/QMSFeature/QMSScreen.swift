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
import GalleryFeature
import Models

@ViewAction(for: QMSFeature.self)
public struct QMSScreen: View {
    
    // MARK: - Properties
    
    @Perception.Bindable public var store: StoreOf<QMSFeature>
    @Environment(\.tintColor) private var tintColor
    @Environment(\.backgroundColors) private var backgroundColors
    @Environment(\.dismiss) private var dismiss
    
    // MARK: - Init
    
    public init(store: StoreOf<QMSFeature>) {
        self.store = store
    }

    // MARK: - Fullscreen attachment presentation
    
    @State private var galleryModel: GalleryModel?
    @State private var fullscreenFile: FullscreenFile?
    @State private var isInputFocused = false
    
    private struct FullscreenFile: Identifiable {
        let id = UUID()
        let url: URL
    }
    
    /// Reference box for the attachments dictionary. ExyteChat's table
    /// coordinator keeps the `messageBuilder` closure from the first view
    /// evaluation forever, so a captured dictionary value would go stale for
    /// messages sent later — the closure reads this box instead, which body
    /// refreshes on every store change.
    private final class AttachmentsIndex {
        var byId: [String: [Models.Attachment]] = [:]
        
        @discardableResult
        func update(_ newValue: [String: [Models.Attachment]]) -> [String: [Models.Attachment]] {
            byId = newValue
            return newValue
        }
    }
    
    @State private var attachmentsIndex = AttachmentsIndex()
    
    // MARK: - Body
    
    public var body: some View {
        WithPerceptionTracking {
            let _ = attachmentsIndex.update(
                (store.chat?.messages ?? []).reduce(
                    into: [String: [Models.Attachment]]()
                ) { result, message in
                    result[String(message.id)] = message.attachments
                }
            )

            ZStack {
                backgroundColors.primary
                    .ignoresSafeArea()
                
                if store.chat != nil {
                    ChatView(
                        messages: store.messages,
                        messageBuilder: { message, positionInGroup, positionInMessagesSection, _, onShowContextMenu, _, _ in
                            let messageId = Int(message.id)
                            return WithPerceptionTracking {
                                let isSelecting = store.isSelectingMessages && messageId != nil
                                let isSelected = messageId.map { store.selectedMessageIds.contains($0) } ?? false
                                QMSMessageRow(
                                    message: message,
                                    positionInGroup: positionInGroup,
                                    positionInMessagesSection: positionInMessagesSection,
                                    attachments: attachmentsIndex.byId[message.id] ?? [],
                                    isSelecting: isSelecting,
                                    isSelected: isSelected,
                                    isInteractionDisabled: store.isDeletingMessage,
                                    onToggleSelection: {
                                        guard let messageId else { return }
                                        send(.toggleMessageSelection(messageId))
                                    },
                                    onShowContextMenu: onShowContextMenu,
                                    onUrlTap: { url in send(.urlTapped(url)) },
                                    onImageTap: { model in
                                        galleryModel = model
                                    },
                                    onFileTap: { attachment in
                                        fullscreenFile = FullscreenFile(
                                            url: attachment.metadata?.url ?? Self.dlURL(for: attachment)
                                        )
                                    }
                                )
                                .animation(.easeInOut(duration: 0.18), value: isSelecting)
                                .animation(.easeInOut(duration: 0.15), value: isSelected)
                            }
                        },
                        inputViewBuilder: { text, _, _, inputViewStyle, inputViewActionClosure, _ in
                            WithPerceptionTracking {
                                Group {
                                    switch inputViewStyle {
                                    case .message:
                                        if store.isSelectingMessages {
                                            SelectionBarView()
                                        } else {
                                            InputView(text: text)
                                        }
                                    case .signature:
                                        EmptyView()
                                    }
                                }
                            }
                        },
                        messageMenuAction: { (action: ChatAction, _, message) in
                            handleMessageMenuAction(action, message: message)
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
                    // The row presents the menu itself on long press so the
                    // gesture can be inert while selecting messages.
                    .showMessageMenuOnLongPress(false)
                    .keyboardDismissMode(.interactive)
                    .enableLoadMore { _ in
                        await send(.loadMoreTriggered)
                    }
                    .linkPreviewsDisabled()
                    .setAvailableInputs([.text])
                    .chatTheme(qmsChatTheme)
                    .environment(\.openURL, OpenURLAction(handler: { url in
                        send(.urlTapped(url))
                        return .handled
                    }))
                    // Parse every loaded message into the row render cache
                    // in small slices right after the list arrives, so
                    // scrolling hits warm entries instead of paying the BB
                    // pipeline per newly visible row. Restarts when older
                    // pages are prepended (message count changes).
                    .task(id: store.messages.count) {
                        await QMSMessageRow.warmBuildCache(
                            texts: store.messages.map(\.text)
                        )
                    }
                } else {
                    PDALoader()
                        .frame(width: 24, height: 24)
                }
            }
            .navigationBarBackButtonHidden(true)
            .background(SwipeBackRestorer())
            .navigationTitle(navigationTitleText)
            ._toolbarTitleDisplayMode(.inline)
            .toolbar {
                toolbarContent
            }
            .alert($store.scope(\.$alert, action: \.alert))
            .confirmationDialog(
                deleteConfirmationTitle,
                isPresented: $store.isDeleteMessageConfirmationPresented,
                titleVisibility: .visible
            ) {
                if store.pendingDeleteCanDeleteForAll {
                    Button(
                        String(localized: "qms.delete.message.forAll", bundle: .module),
                        role: .destructive
                    ) {
                        send(.deleteMessageConfirmed(forAll: true))
                    }
                }
                Button(
                    String(localized: "qms.delete.message.forMe", bundle: .module),
                    role: .destructive
                ) {
                    send(.deleteMessageConfirmed(forAll: false))
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            }
            .onAppear {
                send(.onAppear)
            }
            .fullScreenCover(item: $galleryModel) { model in
                TabViewGallery(model: model)
            }
            .fullScreenCover(item: $fullscreenFile) { file in
                QuickLookPreview(url: file.url)
            }
        }
    }
    
    private var navigationTitleText: String {
        guard store.isSelectingMessages else {
            return store.title
        }
        let count = store.selectedMessageIds.count
        guard count > 0 else {
            return String(localized: "qms.selection.title.empty", bundle: .module)
        }
        return String(localized: "qms.selection.title.count \(count)", bundle: .module)
    }
    
    private var deleteConfirmationTitle: Text {
        let count = store.pendingDeleteMessageIds.count
        if count > 1 {
            return Text(String(localized: "qms.delete.messages.title \(count)", bundle: .module))
        }
        return Text("qms.delete.message.title", bundle: .module)
    }
    
    private var shouldShowSelectionToolbarItem: Bool {
        store.isSelectingMessages || (store.chat != nil && !store.selectableMessageIds.isEmpty)
    }
    
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.backward")
                    .fontWeight(.semibold)
                    .foregroundStyle(tintColor)
            }
            .accessibilityLabel(Text("qms.back", bundle: .module))
        }

        if shouldShowSelectionToolbarItem {
            ToolbarItem(placement: .topBarTrailing) {
                WithPerceptionTracking {
                    if store.isSelectingMessages {
                        Button {
                            send(.cancelSelectionButtonTapped)
                        } label: {
                            Text("Cancel", bundle: .module)
                        }
                        .disabled(store.isDeletingMessage)
                    } else {
                        Button {
                            dismissKeyboard()
                            send(.selectMessagesButtonTapped)
                        } label: {
                            Image(systemSymbol: .checkmarkCircle)
                        }
                        .disabled(store.isDeletingMessage || store.isSending)
                        .accessibilityLabel(Text("qms.message.select", bundle: .module))
                    }
                }
            }
        }
    }
    
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
    
    /// Legacy download link for attachments that carry no direct URL
    /// (same format the forum uses for file attachments).
    static func dlURL(for attachment: Models.Attachment) -> URL {
        let base = "https://4pda.to/forum/dl/post/\(attachment.id)/\(attachment.name)"
        let encoded = base.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? base
        return URL(string: encoded) ?? URL(string: "https://4pda.to")!
    }

    private var canDeleteSelectedMessages: Bool {
        !store.selectedMessageIds.isEmpty && !store.isDeletingMessage
    }
    
    private var selectionDeleteButtonTitle: String {
        let count = store.selectedMessageIds.count
        guard count > 0 else {
            return String(localized: "qms.message.delete", bundle: .module)
        }
        return String(localized: "qms.selection.delete.count \(count)", bundle: .module)
    }
    
    private func SelectionBarView() -> some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 12) {
                Button {
                    send(.toggleSelectAllMessagesButtonTapped)
                } label: {
                    Text(
                        store.areAllMessagesSelected
                            ? LocalizedStringKey("qms.selection.deselectAll")
                            : LocalizedStringKey("qms.selection.selectAll"),
                        bundle: .module
                    )
                    .font(.body)
                    .foregroundStyle(
                        store.isDeletingMessage ? Color(.systemGray) : tintColor
                    )
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(store.isDeletingMessage || store.selectableMessageIds.isEmpty)
                
                Spacer(minLength: 8)
                
                Button(role: .destructive) {
                    send(.deleteSelectedMessagesButtonTapped)
                } label: {
                    HStack(spacing: 6) {
                        if store.isDeletingMessage {
                            ProgressView()
                                .progressViewStyle(.circular)
                        } else {
                            Image(systemSymbol: .trash)
                        }
                        Text(selectionDeleteButtonTitle)
                            .fontWeight(.semibold)
                    }
                    .font(.body)
                    .foregroundStyle(
                        canDeleteSelectedMessages ? Color(.red) : Color(.systemGray)
                    )
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canDeleteSelectedMessages)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(backgroundColors.primary)
        }
        .animation(.default, value: store.isDeletingMessage)
    }
    
    private func handleMessageMenuAction(_ action: ChatAction, message: ExyteChat.Message) {
        switch action {
        case .copy:
            UIPasteboard.general.string = message.text
        case .select:
            guard let messageId = Int(message.id) else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            dismissKeyboard()
            send(.selectMessageFromMenu(messageId: messageId))
        case .delete:
            guard let messageId = Int(message.id) else { return }
            send(.deleteMessageTapped(
                messageId: messageId,
                isOwnMessage: message.user.isCurrentUser
            ))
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
                    maxHeight: 120,
                    onFocusChange: { isInputFocused = $0 }
                )
                .padding()
                .background(Color(.Background.quaternary), in: .rect(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(
                            isInputFocused ? tintColor : tintColor.opacity(0.5),
                            lineWidth: 1
                        )
                }
                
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
    
    // Kept out of `body` so the compiler does not have to type-check the
    // whole ChatView expression together with this nested initializer.
    private var qmsChatTheme: ChatTheme {
        ChatTheme(
            colors: ChatTheme
                .Colors(
                    mainBG: backgroundColors.primary,
                    messageMyBG: Color(.Background.quaternary),
                    messageReadStatus: tintColor,
                    messageMyText: Color(.Labels.primary),
                    messageMyTimeText: Color(.systemGray),
                    messageFriendBG: Color(.Background.quaternary),
                    messageFriendText: Color(.Labels.primary),
                    messageFriendTimeText: Color(.systemGray),
                    statusGray: tintColor,
                    sendButtonBackground: tintColor
                )
        )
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
                        .foregroundStyle(store.showBBPanel ? tintColor : tintColor.opacity(0.5))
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
                            .foregroundStyle(store.showUploadBox || hasFiles ? tintColor : tintColor.opacity(0.5))
                    }
                
                if hasFiles {
                    Text("\(store.upload.files.count)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(tintColor))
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
                .fill(store.isSending || canSend(text: text) ? tintColor : tintColor.opacity(0.5))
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

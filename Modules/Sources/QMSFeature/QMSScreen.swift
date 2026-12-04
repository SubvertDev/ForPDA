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
import BBPanelFeature
import Models
import NukeUI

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
                        messageBuilder: { message, positionInGroup, _, _, showContextMenu, _, showAttachment in
                            WithPerceptionTracking {
                                QMSMessageView(
                                    message: message,
                                    positionInGroup: positionInGroup,
                                    nodes: store.nodes[message.id] ?? [],
                                    files: store.files[message.id] ?? [],
                                    onUrlTap: { url in send(.urlTapped(url)) },
                                    onAttachmentTap: showAttachment,
                                    onLongPress: showContextMenu
                                )
                            }
                        },
                        inputViewBuilder: { _, _, _, inputViewStyle, _, _ in
                            WithPerceptionTracking {
                                switch inputViewStyle {
                                case .message:
                                    Composer()
                                case .signature:
                                    EmptyView()
                                }
                            }
                        },
                        messageMenuAction: { (action: ChatAction, _, message) in
                            if case .copy = action {
                                UIPasteboard.general.string = message.text
                            }
                        },
                        localization: Self.chatLocalization,
                        didSendMessage: { _ in }
                    )
                    .keyboardDismissMode(.interactive)
                    .enableLoadMore { _ in
                        await send(.loadMoreTriggered)
                    }
                    .linkPreviewsDisabled()
                    .setAvailableInputs([.text])
                    .chatTheme(
                        ChatTheme(
                            colors: ChatTheme.Colors(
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

    // MARK: - Composer

    @ViewBuilder
    private func Composer() -> some View {
        VStack(spacing: 8) {
            if store.isBBPanelShown {
                BBPanelView(store: store.scope(\.bbPanel, action: \.bbPanel))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if !store.bbPanel.existsFiles.isEmpty {
                AttachedFilesBadge()
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    send(.bbPanelButtonTapped)
                } label: {
                    Image(systemSymbol: store.isBBPanelShown ? .xmark : .paperclip)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(tintColor)
                        .frame(width: 44, height: 44)
                        .background(Color(.Background.quaternary), in: Circle())
                }

                SelectableTextView(
                    content: $store.draftText,
                    selection: $store.textRange,
                    placeholder: LocalizedStringResource("qms.textfield.placeholder", bundle: .module),
                    isFocused: $store.isInputFocused
                )
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(Color(.Background.quaternary), in: .rect(cornerRadius: 22))

                Button {
                    send(.sendMessageButtonTapped)
                } label: {
                    Circle()
                        .fill(store.canSend || store.isSending ? Color(.Theme.primary) : Color(.Labels.quintuple))
                        .frame(width: 44, height: 44)
                        .overlay {
                            if store.isSending || store.bbPanel.isUploading {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(.white)
                            } else {
                                Image(systemSymbol: .arrowUp)
                                    .bold()
                                    .foregroundStyle(.white)
                            }
                        }
                }
                .disabled(!store.canSend)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .animation(.default, value: store.isSending)
        .animation(.default, value: store.isBBPanelShown)
    }

    @ViewBuilder
    private func AttachedFilesBadge() -> some View {
        Button {
            send(.bbPanelButtonTapped)
        } label: {
            HStack(spacing: 6) {
                Image(systemSymbol: .paperclip)
                Text("qms.attachments.count \(store.bbPanel.existsFiles.count)", bundle: .module)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(tintColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(.Background.quaternary), in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Localization

    private static let chatLocalization = ChatLocalization(
        inputPlaceholder: "",
        signatureText: "",
        cancelButtonText: String(localized: "Cancel", bundle: .module),
        recentToggleText: "",
        waitingForNetwork: "",
        recordingText: "",
        replyToText: ""
    )
}

// MARK: - Message View

struct QMSMessageView: View {

    @Environment(\.tintColor) private var tintColor

    let message: ExyteChat.Message
    let positionInGroup: PositionInUserGroup
    let nodes: [UITopicType]
    let files: [Models.Attachment]
    let onUrlTap: (URL) -> Void
    let onAttachmentTap: (ExyteChat.Attachment) -> Void
    let onLongPress: () -> Void

    private static let avatarSize: CGFloat = 32

    private var isCurrentUser: Bool { message.user.isCurrentUser }

    /// Avatar is shown once per group of consecutive messages, next to the last one
    private var isLastInGroup: Bool {
        positionInGroup == .last || positionInGroup == .single
    }

    private var isFirstInGroup: Bool {
        positionInGroup == .first || positionInGroup == .single
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isCurrentUser {
                Spacer(minLength: 48)
            } else {
                Avatar()
            }

            VStack(alignment: .leading, spacing: 6) {
                if !message.attachments.isEmpty {
                    Images()
                }

                ForEach(files, id: \.id) { file in
                    FileRow(file)
                }

                if let plainText {
                    // Simple text hugs its content and keeps time on the same line
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text(plainText)
                            .environment(\.openURL, OpenURLAction { url in
                                onUrlTap(url)
                                return .handled
                            })
                        TimeLabel()
                    }
                } else {
                    ForEach(nodes, id: \.self) { node in
                        TopicView(type: node, nestLevel: 3, userSession: nil, onUrlTap: onUrlTap)
                    }

                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        TimeLabel()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                isCurrentUser ? AnyShapeStyle(tintColor.opacity(0.15)) : AnyShapeStyle(Color(.Background.quaternary)),
                in: .rect(cornerRadius: 18)
            )
            .contentShape(.rect(cornerRadius: 18))
            .onLongPressGesture(perform: onLongPress)

            if !isCurrentUser { Spacer(minLength: 40) }
        }
        .padding(.horizontal, 12)
        .padding(.top, isFirstInGroup ? 6 : 1)
        .padding(.bottom, 1)
    }

    /// Message that is just a formatted text (no quotes, code, spoilers etc.)
    private var plainText: AttributedString? {
        guard nodes.count == 1, case let .text(text) = nodes[0] else { return nil }
        return text
    }

    // MARK: - Time

    @ViewBuilder
    private func TimeLabel() -> some View {
        HStack(spacing: 3) {
            Text(message.createdAt, style: .time)
            if isCurrentUser, let status = message.status {
                Image(systemSymbol: status == .read ? .checkmarkCircleFill : .checkmarkCircle)
                    .foregroundStyle(tintColor)
            }
        }
        .font(.caption2)
        .foregroundStyle(Color(.systemGray))
        .fixedSize()
    }

    // MARK: - Avatar

    @ViewBuilder
    private func Avatar() -> some View {
        if isLastInGroup, let url = message.user.avatarURL {
            LazyImage(url: url) { state in
                if let image = state.image {
                    image.resizable().scaledToFill()
                } else {
                    Color(.Labels.quintuple).opacity(0.3)
                }
            }
            .frame(width: Self.avatarSize, height: Self.avatarSize)
            .clipShape(Circle())
        } else {
            Color.clear.frame(width: Self.avatarSize, height: Self.avatarSize)
        }
    }

    // MARK: - Images

    @ViewBuilder
    private func Images() -> some View {
        VStack(spacing: 4) {
            ForEach(message.attachments) { attachment in
                AsyncImage(url: attachment.thumbnail) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    } else {
                        Color(.Labels.quintuple).opacity(0.2)
                            .frame(height: 160)
                            .overlay { ProgressView() }
                    }
                }
                .frame(maxWidth: 260)
                .clipShape(.rect(cornerRadius: 12))
                .onTapGesture {
                    onAttachmentTap(attachment)
                }
            }
        }
    }

    // MARK: - File Row

    @ViewBuilder
    private func FileRow(_ file: Models.Attachment) -> some View {
        Button {
            let link = "https://4pda.to/forum/dl/post/\(file.id)/\(file.name)"
            if let url = URL(string: link.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? link) {
                onUrlTap(url)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemSymbol: .arrowDownDoc)
                    .font(.title3)
                    .foregroundStyle(tintColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.subheadline)
                        .foregroundStyle(Color(.Labels.primary))
                        .lineLimit(2)
                    Text(file.sizeString)
                        .font(.caption)
                        .foregroundStyle(Color(.Labels.teritary))
                }
            }
        }
        .buttonStyle(.plain)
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

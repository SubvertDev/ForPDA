//
//  QMSMessageRow.swift
//  QMSFeature
//

import SwiftUI
import ExyteChat
import Foundation
import BBBuilder
import SharedUI
import TopicBuilder

/// Chat row rendered through QMS's custom `messageBuilder`.
///
/// The chrome (avatar, bubble, time, status) mirrors ExyteChat's internal
/// `MessageView`, while the message content goes through the forum's
/// `TopicNodeBuilder` → `TopicView` pipeline — the exact chain used for
/// forum posts — so BB codes render the same way as in topics: code
/// blocks, tappable spoilers, quotes, lists, colors, sizes and links.
struct QMSMessageRow: View {

    @Environment(\.chatTheme) private var theme

    let message: Message
    let positionInGroup: PositionInUserGroup
    let positionInMessagesSection: PositionInMessagesSection
    let onUrlTap: (URL) -> Void

    // Mirrors ExyteChat's MessageView layout constants.
    private enum Metrics {
        static let screenEdge: CGFloat = 12
        static let avatarTrailing: CGFloat = 8
        static let textHPadding: CGFloat = 12
        static let textVPadding: CGFloat = 8
        static let bubbleRadius: CGFloat = 20
        static let oppositeSidePadding: CGFloat = 70
        static let sameSidePadding: CGFloat = 6
        static let avatarSize: CGFloat = 32
        static let statusSize: CGFloat = 12
        static let statusTrailing: CGFloat = 6
    }

    private var isMine: Bool { message.user.isCurrentUser }

    // MARK: - Body

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if !isMine {
                avatar
            }

            bubble

            if isMine, let status = message.status {
                statusView(status)
            }
        }
        .padding(.top, topPadding)
        .padding(.trailing, isMine ? Metrics.sameSidePadding : 0)
        .padding(isMine ? .leading : .trailing, Metrics.oppositeSidePadding)
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
    }

    private var topPadding: CGFloat {
        let groupIsTop = positionInGroup == .first || positionInGroup == .single
        let sectionIsTop = positionInMessagesSection == .first || positionInMessagesSection == .single
        return groupIsTop && !sectionIsTop ? 8 : 4
    }

    // MARK: - Avatar

    private var showAvatar: Bool {
        positionInGroup == .single || positionInGroup == .last
    }

    @ViewBuilder
    private var avatar: some View {
        Group {
            if showAvatar {
                avatarContent
                    .frame(width: Metrics.avatarSize, height: Metrics.avatarSize)
                    .clipShape(Circle())
                    .contentShape(Circle())
            } else {
                Color.clear
                    .frame(width: Metrics.avatarSize, height: Metrics.avatarSize)
            }
        }
        .padding(.leading, Metrics.screenEdge)
        .padding(.trailing, Metrics.avatarTrailing)
    }

    @ViewBuilder
    private var avatarContent: some View {
        if let url = message.user.avatarURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure, .empty:
                    avatarPlaceholder
                @unknown default:
                    avatarPlaceholder
                }
            }
        } else {
            avatarPlaceholder
        }
    }

    private var avatarPlaceholder: some View {
        ZStack {
            Circle()
                .fill(Color(.Background.quaternary))
            Text(String(message.user.name.prefix(1)).uppercased())
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(.systemGray))
        }
    }

    // MARK: - Bubble

    private var forumNodes: [UITopicType] {
        TopicNodeBuilder(text: Self.preprocessed(message.text), attachments: []).build()
    }

    @ViewBuilder
    private var bubble: some View {
        let nodes = forumNodes

        VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
            if isCompact(nodes) {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    content(nodes)
                    timeView
                }
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    content(nodes)
                    timeView
                }
            }
        }
        .padding(.horizontal, Metrics.textHPadding)
        .padding(.vertical, Metrics.textVPadding)
        .background {
            RoundedRectangle(cornerRadius: Metrics.bubbleRadius)
                .fill(messageBackground)
        }
    }

    private func content(_ nodes: [UITopicType]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(nodes, id: \.self) { node in
                TopicView(
                    type: node,
                    nestLevel: 1,
                    attachments: [],
                    userSession: nil,
                    onUrlTap: onUrlTap
                )
            }
        }
    }

    /// Short single-line plain messages keep the time inline, like the
    /// default ExyteChat layout.
    private func isCompact(_ nodes: [UITopicType]) -> Bool {
        guard message.text.count <= 24, !message.text.contains("\n") else { return false }
        return nodes.allSatisfy { node in
            if case .text = node { return true }
            return false
        }
    }

    private var timeView: some View {
        Text(message.createdAt, format: .dateTime.hour().minute())
            .font(.caption2)
            .foregroundStyle(
                isMine ? theme.colors.messageMyTimeText : theme.colors.messageFriendTimeText
            )
    }

    // Inline copy of the library's internal ChatTheme.Colors.messageBG(_:).
    private var messageBackground: Color {
        switch message.user.type {
        case .current: theme.colors.messageMyBG
        case .other: theme.colors.messageFriendBG
        case .system: theme.colors.messageSystemBG
        }
    }

    // MARK: - Status

    private func statusImage(for status: Message.Status) -> (Image, Color) {
        switch status {
        case .sending:
            (theme.images.message.sending, theme.colors.statusGray)
        case .sent:
            (theme.images.message.sent, theme.colors.statusGray)
        case .delivered:
            (theme.images.message.delivered, theme.colors.statusGray)
        case .read:
            (theme.images.message.read, theme.colors.messageReadStatus)
        case .error:
            (theme.images.message.error, theme.colors.statusError)
        }
    }

    private func statusView(_ status: Message.Status) -> some View {
        let (image, color) = statusImage(for: status)
        return image
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(color)
            .frame(width: Metrics.statusSize, height: Metrics.statusSize)
            .padding(.leading, 4)
            .padding(.trailing, Metrics.statusTrailing)
    }

    // MARK: - Text normalization

    /// Prepare raw QMS text for the forum BB pipeline:
    /// 1. restore brackets that servers/other clients may HTML-escape
    ///    (`&#91;`/`&#93;` — the pipeline tokenizes before decoding HTML
    ///    entities, so escaped tags would otherwise surface as raw text);
    /// 2. lowercase known BB tag names — the pipeline's second pass matches
    ///    tag names case-sensitively, so `[HIDE]` must become `[hide]`;
    /// 3. rewrite attachment tags into `[url]` download links.
    private static func preprocessed(_ text: String) -> String {
        let unescaped = text
            .replacingOccurrences(of: "&#91;", with: "[")
            .replacingOccurrences(of: "&#93;", with: "]")
            .replacingOccurrences(of: "&#x5B;", with: "[", options: .caseInsensitive)
            .replacingOccurrences(of: "&#x5D;", with: "]", options: .caseInsensitive)
            .replacingOccurrences(of: "\\[", with: "[")
            .replacingOccurrences(of: "\\]", with: "]")
        let normalized = lowercasingKnownTags(unescaped)
        let withServerTags = replacing(
            pattern: #"\[attachment=([^,\]]+),(\d+)\]"#,
            in: normalized
        ) { match, original in
            let ns = original as NSString
            return urlTag(
                id: ns.substring(with: match.range(at: 2)),
                name: ns.substring(with: match.range(at: 1))
            )
        }
        return replacing(
            pattern: #"\[attachment="?(\d+):([^"\]]+)"?\]"#,
            in: withServerTags
        ) { match, original in
            let ns = original as NSString
            return urlTag(
                id: ns.substring(with: match.range(at: 1)),
                name: ns.substring(with: match.range(at: 2))
            )
        }
    }

    /// Lowercases tag names the BB parser knows (`[HIDE]` → `[hide]`),
    /// leaving attributes and unknown tags untouched.
    private static func lowercasingKnownTags(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\[(\/?)([A-Za-z][A-Za-z0-9]*)"#) else {
            return text
        }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        let result = NSMutableString(string: text)
        for match in matches.reversed() {
            let nameRange = match.range(at: 2)
            let name = nsText.substring(with: nameRange)
            let lowercased = name.lowercased()
            guard name != lowercased, BBTag(rawValue: lowercased) != nil else { continue }
            result.replaceCharacters(in: nameRange, with: lowercased)
        }
        return result as String
    }

    private static func replacing(
        pattern: String,
        in text: String,
        transform: (NSTextCheckingResult, String) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { return text }

        let result = NSMutableString(string: text)
        // Replace from the end so earlier ranges stay valid.
        for match in matches.reversed() {
            result.replaceCharacters(in: match.range, with: transform(match, text))
        }
        return result as String
    }

    private static func urlTag(id: String, name: String) -> String {
        let base = "https://4pda.to/forum/dl/post/\(id)/\(name)"
        let encoded = base.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? base
        return "[url=\(encoded)]\(name)[/url]"
    }
}

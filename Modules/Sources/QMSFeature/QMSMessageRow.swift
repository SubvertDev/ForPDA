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
import Models
import NukeUI
import SkeletonUI
import SFSafeSymbols
import GalleryFeature
import UIKit

/// Chat row rendered through QMS's custom `messageBuilder`.
///
/// The chrome (avatar, bubble, time, status) mirrors ExyteChat's internal
/// `MessageView`, while the message content goes through the forum's
/// `TopicNodeBuilder` → `TopicView` pipeline — the exact chain used for
/// forum posts — so BB codes render the same way as in topics: code
/// blocks, tappable spoilers, quotes, lists, colors, sizes and links.
struct QMSMessageRow: View {

    @Environment(\.chatTheme) private var theme
    @Environment(\.tintColor) private var tintColor

    let message: Message
    let positionInGroup: PositionInUserGroup
    let positionInMessagesSection: PositionInMessagesSection
    let attachments: [Models.Attachment]
    let isSelecting: Bool
    let isSelected: Bool
    let isInteractionDisabled: Bool
    let onToggleSelection: () -> Void
    let onShowContextMenu: () -> Void
    let onUrlTap: (URL) -> Void
    let onImageTap: (GalleryModel) -> Void
    let onFileTap: (Models.Attachment) -> Void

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
        if isSelecting {
            selectionRow
        } else {
            messageRow
        }
    }

    private var messageRow: some View {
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
        // ExyteChat's built-in row long-press is disabled for this chat
        // (showMessageMenuOnLongPress(false)); present the menu here.
        // The empty tap works around the iOS 17 scroll/drag bug.
        .simultaneousGesture(
            TapGesture().onEnded {}
        )
        .onLongPressGesture {
            guard !isInteractionDisabled else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onShowContextMenu()
        }
    }

    /// Selection mode: checkmark/circle indicator, tinted highlight and
    /// tap-to-toggle; the row content itself stops reacting to touches.
    private var selectionRow: some View {
        HStack(alignment: .center, spacing: 0) {
            selectionIndicator
                .padding(.leading, Metrics.screenEdge)
                .padding(.trailing, 4)

            messageRow
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? tintColor.opacity(0.12) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isInteractionDisabled else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            onToggleSelection()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var selectionIndicator: some View {
        Image(systemSymbol: isSelected ? .checkmarkCircleFill : .circle)
            .font(.system(size: 22))
            .foregroundStyle(isSelected ? tintColor : Color(.systemGray))
            .frame(width: 22, height: 22)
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

    private var processed: (text: String, imageUrls: [URL]) {
        Self.preprocessed(message.text)
    }

    private struct BuiltContent {
        let nodes: [UITopicType]
        let imageUrls: [URL]
    }

    private var builtContent: BuiltContent {
        var urls: [URL] = []
        let built = TopicNodeBuilder(text: processed.text, attachments: []).build()
        let nodes = built.compactMap { extractRemoteImages(from: $0, urls: &urls) }
        return BuiltContent(nodes: nodes, imageUrls: urls)
    }

    private var forumNodes: [UITopicType] {
        builtContent.nodes
    }

    /// One previewable image: the thumbnail shown in the grid plus the
    /// attachment id the gallery uses to resolve the full-resolution URL.
    private struct PreviewImage {
        let thumb: URL
        let attachmentId: Int?
    }

    private var previewImages: [PreviewImage] {
        var result: [PreviewImage] = []
        var seen = Set<URL>()
        func add(_ thumb: URL, id: Int?) {
            guard seen.insert(thumb).inserted else { return }
            result.append(PreviewImage(thumb: thumb, attachmentId: id))
        }
        // Dictionary-backed attachments (kept fresh via AttachmentsIndex).
        // Only metadata.url is usable here: the legacy download link is
        // behind a Cloudflare challenge that Nuke cannot pass (black image).
        for attachment in imageAttachments {
            if let thumb = attachment.metadata?.url {
                add(thumb, id: attachment.id)
            }
        }
        // The message value itself carries its image attachments — value data
        // shared by the list row and the long-press menu, independent of when
        // the row's dictionary closure was captured.
        for attachment in message.attachments where attachment.type == .image {
            add(attachment.thumbnail, id: Int(attachment.id))
        }
        for url in processed.imageUrls {
            add(url, id: nil)
        }
        for url in builtContent.imageUrls {
            add(url, id: nil)
        }
        return result
    }

    private var allImageUrls: [URL] {
        previewImages.map(\.thumb)
    }

    /// Removes remote-image attachments embedded in text nodes — BB `[img]`
    /// tags become `AsyncTextAttachment`s sized for a full-width forum post,
    /// which overflow a narrow chat bubble — and collects their URLs for the
    /// thumbnail grid. Local attachments (smiles, snapback icons) stay.
    private func extractRemoteImages(from node: UITopicType, urls: inout [URL]) -> UITopicType? {
        switch node {
        case .image(let url):
            urls.append(url)
            return nil

        case .text(let attributed):
            let mutable = NSMutableAttributedString(
                attributedString: NSAttributedString(attributed)
            )
            var found: [(url: URL, range: NSRange)] = []
            mutable.enumerateAttribute(
                .attachment,
                in: NSRange(location: 0, length: mutable.length)
            ) { value, range, _ in
                guard let attachment = value as? AsyncTextAttachment,
                      let url = attachment.attachmentUrl else { return }
                found.append((url, range))
            }
            guard !found.isEmpty else { return node }
            for item in found.reversed() {
                urls.append(item.url)
                mutable.deleteCharacters(in: item.range)
            }
            return .text(AttributedString(mutable))

        case .left(let children):
            return .left(children.compactMap { extractRemoteImages(from: $0, urls: &urls) })
        case .right(let children):
            return .right(children.compactMap { extractRemoteImages(from: $0, urls: &urls) })
        case .center(let children):
            return .center(children.compactMap { extractRemoteImages(from: $0, urls: &urls) })
        case .spoiler(let children, let attributed):
            return .spoiler(children.compactMap { extractRemoteImages(from: $0, urls: &urls) }, attributed)
        case .quote(let children, let type):
            return .quote(children.compactMap { extractRemoteImages(from: $0, urls: &urls) }, type)
        case .hide(let children, let count):
            return .hide(children.compactMap { extractRemoteImages(from: $0, urls: &urls) }, count)
        case .list(let children, let type):
            return .list(children.compactMap { extractRemoteImages(from: $0, urls: &urls) }, type)
        case .notice(let children, let type):
            return .notice(children.compactMap { extractRemoteImages(from: $0, urls: &urls) }, type)
        case .bullet(let children):
            return .bullet(children.compactMap { extractRemoteImages(from: $0, urls: &urls) })

        default:
            return node
        }
    }

    private func galleryModel(for url: URL) -> GalleryModel {
        let images = previewImages
        let index = images.firstIndex(where: { $0.thumb == url }) ?? 0
        // Thumbnails render immediately; the gallery upgrades attachment
        // entries to full-resolution URLs via getAttachment(id:) — the same
        // proven path the forum gallery uses. Text-derived images (-1) have
        // no attachment id and keep their direct, full-size URLs.
        return GalleryModel(
            urls: images.map(\.thumb),
            ids: images.map { $0.attachmentId ?? -1 },
            selectedId: index
        )
    }

    @ViewBuilder
    private var bubble: some View {
        let nodes = forumNodes

        VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
            // Gate on the actual preview content, not just the dictionary
            // parameter: ExyteChat's table coordinator freezes the builder
            // closure from its first evaluation, so `attachments` can be stale
            // for messages sent later while `message.attachments` and the
            // text-derived URLs are always fresh.
            if !attachments.isEmpty || !allImageUrls.isEmpty {
                previews
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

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

    // MARK: - Attachment previews

    // Images without metadata have no Nuke-loadable URL (the legacy
    // download link is Cloudflare-challenged) — keep them as file cards
    // that open in QuickLook, which does pass the challenge.
    private var imageAttachments: [Models.Attachment] {
        attachments.filter { $0.type == .image && $0.metadata != nil }
    }

    private var fileAttachments: [Models.Attachment] {
        attachments.filter { !($0.type == .image && $0.metadata != nil) }
    }

    private enum PreviewMetrics {
        static let thumbSize: CGFloat = 64
        static let spacing: CGFloat = 6
        static let columns = 4
        /// A 4 × 2 grid; anything past it collapses into a "+N" cell.
        static let maxVisibleImages = 8
    }

    private var previews: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !allImageUrls.isEmpty {
                let hasOverflow = allImageUrls.count > PreviewMetrics.maxVisibleImages
                let visible = Array(
                    allImageUrls.prefix(
                        hasOverflow ? PreviewMetrics.maxVisibleImages - 1 : PreviewMetrics.maxVisibleImages
                    )
                )
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(PreviewMetrics.thumbSize), spacing: PreviewMetrics.spacing),
                        count: PreviewMetrics.columns
                    ),
                    spacing: PreviewMetrics.spacing
                ) {
                    ForEach(visible, id: \.self) { url in
                        attachmentThumbnail(url)
                    }
                    if hasOverflow {
                        moreCell(
                            count: allImageUrls.count - visible.count,
                            firstHiddenURL: allImageUrls[visible.count]
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ForEach(fileAttachments, id: \.id) { attachment in
                fileCard(attachment)
            }
        }
    }

    /// Overflow cell of the preview grid: "+N" over a dimmed backdrop.
    /// Tapping opens the gallery at the first hidden image.
    private func moreCell(count: Int, firstHiddenURL: URL) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.45))
            Text("+\(count)")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: PreviewMetrics.thumbSize, height: PreviewMetrics.thumbSize)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { onImageTap(galleryModel(for: firstHiddenURL)) }
    }

    private func attachmentThumbnail(_ url: URL) -> some View {
        return LazyImage(url: url) { state in
            Group {
                if let image = state.image {
                    image.resizable().scaledToFill()
                } else {
                    Color(.Background.quaternary)
                }
            }
            .skeleton(with: state.isLoading, shape: .rectangle)
        }
        // Explicit fixed size: layout cannot grow beyond the compact cell
        // no matter what the image reports as its intrinsic size.
        .frame(width: PreviewMetrics.thumbSize, height: PreviewMetrics.thumbSize)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { onImageTap(galleryModel(for: url)) }
    }

    private func fileCard(_ attachment: Models.Attachment) -> some View {
        HStack(spacing: 8) {
            Image(systemSymbol: .docFill)
                .font(.title3)
                .foregroundStyle(Color(.Theme.primary))

            VStack(alignment: .leading, spacing: 1) {
                Text(attachment.name)
                    .font(.subheadline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(Color(.Labels.primary))

                Text(attachment.sizeString)
                    .font(.caption2)
                    .foregroundStyle(Color(.systemGray))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: 200, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onFileTap(attachment) }
    }

    private func content(_ nodes: [UITopicType]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(nodes, id: \.self) { node in
                TopicView(
                    type: node,
                    nestLevel: 1,
                    attachments: [],
                    userSession: nil,
                    onUrlTap: onUrlTap,
                    onImageTap: { url in onImageTap(galleryModel(for: url)) }
                )
                // Keep any drawing (inline images, attachments) inside the
                // bubble width — scaledToFill content must not bleed over
                // neighbouring messages.
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
            }
        }
    }

    /// Short single-line plain messages keep the time inline, like the
    /// default ExyteChat layout.
    private func isCompact(_ nodes: [UITopicType]) -> Bool {
        guard attachments.isEmpty, message.text.count <= 24, !message.text.contains("\n") else { return false }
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
    /// 3. extract `[img]` tags into URLs — they are rendered as thumbnail
    ///    previews instead of unconstrained inline images that overflow
    ///    the chat bubble;
    /// 4. rewrite attachment tags into `[url]` download links.
    private static func preprocessed(_ text: String) -> (text: String, imageUrls: [URL]) {
        let unescaped = text
            .replacingOccurrences(of: "&#91;", with: "[")
            .replacingOccurrences(of: "&#93;", with: "]")
            .replacingOccurrences(of: "&#x5B;", with: "[", options: .caseInsensitive)
            .replacingOccurrences(of: "&#x5D;", with: "]", options: .caseInsensitive)
            .replacingOccurrences(of: "\\[", with: "[")
            .replacingOccurrences(of: "\\]", with: "]")
        let normalized = lowercasingKnownTags(unescaped)

        var imageUrls: [URL] = []
        let withoutImages = replacing(
            pattern: #"\[img(?:=[^\]]*)?\]([^[]+?)\[/img\]"#,
            in: normalized
        ) { match, original in
            let ns = original as NSString
            let raw = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;", with: "&")
            let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? raw
            if let url = URL(string: raw) ?? URL(string: encoded) {
                imageUrls.append(url)
            }
            return ""
        }

        // Some clients embed images as raw HTML instead of BB tags.
        let withoutHtmlImages = replacing(
            pattern: #"<img[^>]*src\s*=\s*["']([^"']+)["'][^>]*>"#,
            in: withoutImages
        ) { match, original in
            let ns = original as NSString
            let raw = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;", with: "&")
            if let url = URL(string: raw) ?? URL(string: raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") {
                imageUrls.append(url)
            }
            return ""
        }

        let withServerTags = replacing(
            pattern: #"\[attachment=([^,\]]+),(\d+)\]"#,
            in: withoutHtmlImages
        ) { match, original in
            let ns = original as NSString
            return urlTag(
                id: ns.substring(with: match.range(at: 2)),
                name: ns.substring(with: match.range(at: 1))
            )
        }
        let withAttachmentLinks = replacing(
            pattern: #"\[attachment="?(\d+):([^"\]]+)"?\]"#,
            in: withServerTags
        ) { match, original in
            let ns = original as NSString
            return urlTag(
                id: ns.substring(with: match.range(at: 1)),
                name: ns.substring(with: match.range(at: 2))
            )
        }
        return (withAttachmentLinks, imageUrls)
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

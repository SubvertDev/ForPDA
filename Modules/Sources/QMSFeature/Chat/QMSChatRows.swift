//
//  QMSChatRows.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import NukeUI
import SFSafeSymbols
import SharedUI
import SwiftUI

// MARK: - Message

struct QMSMessageRow: View {

    let message: QMSChatMessage
    /// Bubble frame in row coordinates, the context menu lifts only the bubble
    var onBubbleFrame: (CGRect) -> Void = { _ in }
    var onRetry: () -> Void = {}
    /// Links from BB blocks and file cards, links in plain text go through `openURL`
    var onURL: (URL) -> Void = { _ in }
    var onImage: (URL) -> Void = { _ in }

    private let avatarSize: CGFloat = 32
    private static let coordinateSpace = "QMSMessageRow"

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isMine {
                Spacer(minLength: 48)
            } else {
                avatar
            }

            bubble
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named(Self.coordinateSpace))
                } action: { frame in
                    onBubbleFrame(frame)
                }
                .opacity(message.status == .sending ? 0.7 : 1)
                .overlay {
                    // Covers links only for failed messages, there a tap means retry
                    if message.status == .failed {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onRetry)
                    }
                }

            if !message.isMine {
                Spacer(minLength: 48)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, message.isFirstInGroup ? 6 : 1)
        .padding(.bottom, message.isLastInGroup ? 6 : 1)
        .coordinateSpace(name: Self.coordinateSpace)
    }

    @ViewBuilder
    private var avatar: some View {
        if let url = message.avatarUrl {
            LazyImage(url: url) { state in
                AvatarImage(state) {
                    Color(.Background.quaternary)
                }
            }
            .frame(width: avatarSize, height: avatarSize)
            .clipShape(Circle())
        } else {
            Color.clear.frame(width: avatarSize, height: avatarSize)
        }
    }

    private var bubble: some View {
        BubbleLayout {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(message.images, id: \.id) { image in
                    QMSImageView(image: image, onTap: onImage)
                }
                ForEach(message.files, id: \.id) { file in
                    QMSFileView(file: file, onTap: onURL)
                }
                if let nodes = message.nodes {
                    ForEach(nodes, id: \.self) { node in
                        TopicView(type: node, nestLevel: 3, userSession: nil, onUrlTap: onURL, onImageTap: onImage)
                    }
                } else if !message.text.characters.isEmpty || (message.images.isEmpty && message.files.isEmpty) {
                    Text(message.text)
                        .foregroundStyle(Color(.Labels.primary))
                        .tint(Color(.Theme.primary))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 3) {
                Text(message.date, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .foregroundStyle(Color(.systemGray))
                statusIcon
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.Background.quaternary), in: .rect(cornerRadius: 18))
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch message.status {
        case .none:
            EmptyView()
        case .sending:
            Image(systemSymbol: .clock)
                .font(.caption2)
                .foregroundStyle(Color(.systemGray))
        case .failed:
            Image(systemSymbol: .exclamationmarkCircleFill)
                .font(.caption)
                .foregroundStyle(.red)
        case .sent:
            Image(systemSymbol: .checkmark)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color(.systemGray))
        case .read:
            Image(systemSymbol: .checkmarkCircleFill)
                .font(.caption2)
                .foregroundStyle(Color(.Theme.primary))
        }
    }
}

// MARK: - Bubble Layout

/// Content on top, time under it on the trailing edge. The bubble is as wide as the wider
/// of them, so a short message doesn't stretch to the full width.
private struct BubbleLayout: Layout {

    var spacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let content = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let footer = subviews[1].sizeThatFits(.unspecified)
        let width = min(max(content.width, footer.width), proposal.width ?? .infinity)
        return CGSize(width: width, height: content.height + spacing + footer.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let content = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY),
            proposal: ProposedViewSize(width: bounds.width, height: content.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY + content.height + spacing),
            anchor: .topTrailing,
            proposal: .unspecified
        )
    }
}

// MARK: - Day

struct QMSDayRow: View {

    let date: Date

    var body: some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(Color(.systemGray))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
    }

    private var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return String(localized: "Today", bundle: .module)
        }
        if calendar.isDateInYesterday(date) {
            return String(localized: "Yesterday", bundle: .module)
        }
        let title = date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        return title.prefix(1).uppercased() + title.dropFirst()
    }
}

// MARK: - Loading

struct QMSLoadingRow: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
    }
}

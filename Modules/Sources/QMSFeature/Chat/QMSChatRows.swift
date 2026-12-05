//
//  QMSChatRows.swift
//  QMSFeature
//

import NukeUI
import SharedUI
import SwiftUI

// MARK: - Message

struct QMSMessageRow: View {

    let message: QMSChatMessage
    /// Bubble frame in row coordinates, used to highlight only the bubble in context menu
    var onBubbleFrame: (CGRect) -> Void = { _ in }
    /// Tap on a message that failed to send
    var onRetry: () -> Void = {}
    /// Links and images inside BB blocks, plain text links go through `openURL` environment
    var onURL: (URL) -> Void = { _ in }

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
                    // Only failed messages react to taps, others keep links tappable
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
            if let nodes = message.nodes {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(nodes, id: \.self) { node in
                        TopicView(type: node, nestLevel: 3, userSession: nil, onUrlTap: onURL, onImageTap: onURL)
                    }
                }
            } else {
                Text(message.text)
                    .foregroundStyle(Color(.Labels.primary))
                    .tint(Color(.Theme.primary))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            HStack(spacing: 3) {
                Text(message.date, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .foregroundStyle(Color(.systemGray))
                
                switch message.status {
                case .none:
                    EmptyView()
                case .sending:
                    Image(systemName: "clock")
                        .font(.caption2)
                        .foregroundStyle(Color(.systemGray))
                case .failed:
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                case .sent:
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(.systemGray))
                case .read:
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(Color(.Theme.primary))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.Background.quaternary), in: .rect(cornerRadius: 18))
    }
}

/// Text on top aligned to leading, footer below aligned to trailing,
/// width is the widest of them so short messages don't stretch the bubble.
private struct BubbleLayout: Layout {
    
    var spacing: CGFloat = 2
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let text = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let footer = subviews[1].sizeThatFits(.unspecified)
        let width = min(max(text.width, footer.width), proposal.width ?? .infinity)
        return CGSize(width: width, height: text.height + spacing + footer.height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let text = subviews[0].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let footer = subviews[1].sizeThatFits(.unspecified)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY),
            proposal: ProposedViewSize(width: bounds.width, height: text.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX, y: bounds.minY + text.height + spacing),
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

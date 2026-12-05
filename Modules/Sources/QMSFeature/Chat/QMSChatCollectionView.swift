//
//  QMSChatCollectionView.swift
//  QMSFeature
//

import SwiftUI
import UIKit

/// Chat feed on UICollectionView: diffable updates, keeps position when older messages are prepended,
/// sticks to the bottom when new messages arrive or keyboard appears.
struct QMSChatCollectionView: UIViewControllerRepresentable {

    let items: [QMSChatItem]
    let hasMoreOlder: Bool
    /// Changing this value scrolls the feed to the bottom
    let scrollToBottomRequest: Int
    /// Opaque screen background, bubbles are translucent and need it under the context menu preview
    let background: Color
    let onLoadOlder: () -> Void
    let onURL: (URL) -> Void
    let onAtBottomChanged: (Bool) -> Void
    let onRetry: (UUID) -> Void
    let onDiscard: (UUID) -> Void

    func makeUIViewController(context: Context) -> QMSChatViewController {
        QMSChatViewController()
    }

    func updateUIViewController(_ controller: QMSChatViewController, context: Context) {
        controller.onLoadOlder = onLoadOlder
        controller.onURL = onURL
        controller.onAtBottomChanged = onAtBottomChanged
        controller.onRetry = onRetry
        controller.onDiscard = onDiscard
        controller.previewBackgroundColor = UIColor(background)
        controller.update(items: items, hasMoreOlder: hasMoreOlder)
        controller.handleScrollToBottomRequest(scrollToBottomRequest)
    }
}

final class QMSChatViewController: UIViewController, UICollectionViewDelegate {

    var onLoadOlder: () -> Void = {}
    var onURL: (URL) -> Void = { _ in }
    var onAtBottomChanged: (Bool) -> Void = { _ in }
    var onRetry: (UUID) -> Void = { _ in }
    var onDiscard: (UUID) -> Void = { _ in }
    var previewBackgroundColor: UIColor = .systemBackground

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!

    private var items: [String: QMSChatItem] = [:]
    /// Bubble frames in cell coordinates, reported by message rows
    private var bubbleFrames: [String: CGRect] = [:]
    private var orderedIds: [String] = []
    private var hasMoreOlder = false
    private var scrollToBottomRequest = 0

    private var isAtBottom = true {
        didSet {
            if oldValue != isAtBottom { onAtBottomChanged(isAtBottom) }
        }
    }
    private var lastBoundsHeight: CGFloat = 0

    /// Distance from the top at which older messages are requested
    private let loadOlderThreshold: CGFloat = 600
    private let bottomTolerance: CGFloat = 60

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: Self.makeLayout())
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .clear
        collectionView.keyboardDismissMode = .interactive
        collectionView.alwaysBounceVertical = true
        collectionView.delegate = self
        view.addSubview(collectionView)

        let registration = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, id in
            guard let self, let item = self.items[id] else { return }
            cell.contentConfiguration = UIHostingConfiguration { self.row(for: item) }
                .margins(.all, 0)
                .minSize(height: 0)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { collectionView, indexPath, id in
            collectionView.dequeueConfiguredReusableCell(using: registration, for: indexPath, item: id)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Keyboard or input bar changed the height, keep the newest message visible
        if collectionView.bounds.height != lastBoundsHeight {
            lastBoundsHeight = collectionView.bounds.height
            if isAtBottom {
                scrollToBottom(animated: false)
            }
        }
    }

    private static func makeLayout() -> UICollectionViewLayout {
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(60))
        let item = NSCollectionLayoutItem(layoutSize: size)
        let group = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)
        return UICollectionViewCompositionalLayout(section: section)
    }

    @ViewBuilder
    private func row(for item: QMSChatItem) -> some View {
        Group {
            switch item.kind {
            case .loadingOlder:
                QMSLoadingRow()
            case let .day(date):
                QMSDayRow(date: date)
            case let .message(message):
                QMSMessageRow(
                    message: message,
                    onBubbleFrame: { [weak self] frame in
                        self?.bubbleFrames[item.id] = frame
                    },
                    onRetry: { [weak self] in
                        if let id = message.outgoingId { self?.onRetry(id) }
                    },
                    onURL: { [weak self] url in
                        self?.onURL(url)
                    }
                )
            }
        }
        .environment(\.openURL, OpenURLAction { [weak self] url in
            self?.onURL(url)
            return .handled
        })
    }

    // MARK: - Update

    func update(items newItems: [QMSChatItem], hasMoreOlder: Bool) {
        self.hasMoreOlder = hasMoreOlder
        let newIds = newItems.map(\.id)
        let newById = Dictionary(newItems.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })

        guard newIds != orderedIds || newById != items else { return }

        let isInitial = orderedIds.isEmpty
        let wasAtBottom = isAtBottom
        let anchor = isInitial || wasAtBottom ? nil : topVisibleAnchor()

        let changedIds = newIds.filter { id in
            if let old = items[id] { return old != newById[id] }
            return false
        }

        items = newById
        orderedIds = newIds
        bubbleFrames = bubbleFrames.filter { newById[$0.key] != nil }

        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        snapshot.appendItems(newIds)
        snapshot.reconfigureItems(changedIds)
        dataSource.apply(snapshot, animatingDifferences: false)

        collectionView.layoutIfNeeded()
        if isInitial || wasAtBottom {
            scrollToBottom(animated: false)
        } else if let anchor {
            restore(anchor)
        }
        updateIsAtBottom()
        loadOlderIfNeeded()
    }

    func handleScrollToBottomRequest(_ request: Int) {
        guard request != scrollToBottomRequest else { return }
        scrollToBottomRequest = request
        scrollToBottom(animated: true)
    }

    // MARK: - Scrolling

    private struct Anchor {
        let id: String
        /// Item top relative to the visible content top
        let offset: CGFloat
    }

    private func topVisibleAnchor() -> Anchor? {
        let visibleTop = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
        let candidates = collectionView.indexPathsForVisibleItems
            .compactMap { indexPath -> (String, CGRect)? in
                guard let id = dataSource.itemIdentifier(for: indexPath),
                      let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else { return nil }
                return (id, frame)
            }
            .filter { $0.1.maxY > visibleTop }
            .sorted { $0.1.minY < $1.1.minY }
        guard let (id, frame) = candidates.first else { return nil }
        return Anchor(id: id, offset: frame.minY - visibleTop)
    }

    private func restore(_ anchor: Anchor) {
        // Cells above the anchor have estimated heights until they are laid out,
        // so a couple of passes are needed for the position to settle
        for _ in 0..<3 {
            guard let indexPath = dataSource.indexPath(for: anchor.id),
                  let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else { return }
            let y = frame.minY - anchor.offset - collectionView.adjustedContentInset.top
            guard abs(collectionView.contentOffset.y - y) > 0.5 else { return }
            collectionView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            collectionView.layoutIfNeeded()
        }
    }

    private func scrollToBottom(animated: Bool) {
        guard let last = orderedIds.last, let indexPath = dataSource.indexPath(for: last) else { return }
        collectionView.scrollToItem(at: indexPath, at: .bottom, animated: animated)
        if !animated {
            // Real cell heights replace estimated ones after the first pass
            collectionView.layoutIfNeeded()
            collectionView.scrollToItem(at: indexPath, at: .bottom, animated: false)
        }
    }

    private func updateIsAtBottom() {
        let visibleBottom = collectionView.contentOffset.y + collectionView.bounds.height - collectionView.adjustedContentInset.bottom
        isAtBottom = visibleBottom >= collectionView.contentSize.height - bottomTolerance
    }

    private func loadOlderIfNeeded() {
        guard hasMoreOlder, !orderedIds.isEmpty, orderedIds.first != QMSChatItem.loadingOlder.id else { return }
        let distanceToTop = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
        if distanceToTop < loadOlderThreshold {
            onLoadOlder()
        }
    }

    // MARK: - UIScrollViewDelegate

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.isTracking || scrollView.isDecelerating else { return }
        updateIsAtBottom()
        loadOlderIfNeeded()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        updateIsAtBottom()
    }

    // MARK: - UICollectionViewDelegate

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first,
              let id = dataSource.itemIdentifier(for: indexPath),
              case let .message(message) = items[id]?.kind else { return nil }

        return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
            var actions: [UIAction] = []
            if message.status == .failed, let id = message.outgoingId {
                actions.append(UIAction(
                    title: String(localized: "Retry", bundle: .module),
                    image: UIImage(systemName: "arrow.clockwise")
                ) { _ in
                    self?.onRetry(id)
                })
            }
            actions.append(UIAction(
                title: String(localized: "Copy", bundle: .module),
                image: UIImage(systemName: "doc.on.doc")
            ) { _ in
                UIPasteboard.general.string = message.plainText
            })
            if message.status == .failed, let id = message.outgoingId {
                actions.append(UIAction(
                    title: String(localized: "Delete", bundle: .module),
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { _ in
                    self?.onDiscard(id)
                })
            }
            return UIMenu(children: actions)
        })
    }

    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfiguration configuration: UIContextMenuConfiguration,
        highlightPreviewForItemAt indexPath: IndexPath
    ) -> UITargetedPreview? {
        bubblePreview(at: indexPath)
    }
    
    func collectionView(
        _ collectionView: UICollectionView,
        contextMenuConfiguration configuration: UIContextMenuConfiguration,
        dismissalPreviewForItemAt indexPath: IndexPath
    ) -> UITargetedPreview? {
        bubblePreview(at: indexPath)
    }
    
    /// Lifts only the message bubble instead of the whole full width row
    private func bubblePreview(at indexPath: IndexPath) -> UITargetedPreview? {
        guard let cell = collectionView.cellForItem(at: indexPath),
              let id = dataSource.itemIdentifier(for: indexPath),
              let frame = bubbleFrames[id],
              cell.bounds.contains(frame) else { return nil }
        
        let parameters = UIPreviewParameters()
        parameters.visiblePath = UIBezierPath(roundedRect: frame, cornerRadius: 18)
        parameters.backgroundColor = previewBackgroundColor
        return UITargetedPreview(view: cell, parameters: parameters)
    }
    
    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        false
    }
}

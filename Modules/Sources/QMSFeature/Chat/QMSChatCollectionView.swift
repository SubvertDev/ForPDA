//
//  QMSChatCollectionView.swift
//  ForPDA
//
//  Created by va1mont on 05.12.2026.
//

import SFSafeSymbols
import SwiftUI
import UIKit

// On iOS 16 SwiftUI scroll views can't keep the position when older messages are inserted above,
// and get slow on long dialogs, so the feed is a collection view with SwiftUI cells.
struct QMSChatCollectionView: UIViewControllerRepresentable {

    let items: [QMSChatItem]
    let hasMoreOlder: Bool
    /// Any change scrolls the feed to the bottom
    let scrollToBottomRequest: Int
    /// Bubbles are translucent, the context menu preview needs an opaque background under them
    let background: Color
    let onLoadOlder: () -> Void
    let onURL: (URL) -> Void
    let onImage: (URL) -> Void
    let onAtBottomChanged: (Bool) -> Void
    let onRetry: (UUID) -> Void
    let onDiscard: (UUID) -> Void

    func makeUIViewController(context: Context) -> QMSChatViewController {
        QMSChatViewController()
    }

    func updateUIViewController(_ controller: QMSChatViewController, context: Context) {
        controller.onLoadOlder = onLoadOlder
        controller.onURL = onURL
        controller.onImage = onImage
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
    var onImage: (URL) -> Void = { _ in }
    var onAtBottomChanged: (Bool) -> Void = { _ in }
    var onRetry: (UUID) -> Void = { _ in }
    var onDiscard: (UUID) -> Void = { _ in }
    var previewBackgroundColor: UIColor = .systemBackground

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!

    private var items: [String: QMSChatItem] = [:]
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

        // Doesn't cancel touches, so links, images and the context menu keep working
        let tap = UITapGestureRecognizer(target: self, action: #selector(hideKeyboard))
        tap.cancelsTouchesInView = false
        collectionView.addGestureRecognizer(tap)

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
        // Keyboard or input bar resized the feed
        if collectionView.bounds.height != lastBoundsHeight {
            lastBoundsHeight = collectionView.bounds.height
            if isAtBottom {
                scrollToBottom(animated: false)
            }
        }
    }

    @objc private func hideKeyboard() {
        view.window?.endEditing(true)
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
                    },
                    onImage: { [weak self] url in
                        self?.onImage(url)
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
        /// From the top of the visible area to the top of the item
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
        // Cells above the anchor have estimated heights until laid out,
        // it takes a couple of passes for the offset to settle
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
            // Same as above, estimated heights are replaced after the first pass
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
                    image: UIImage(systemSymbol: .arrowClockwise)
                ) { _ in
                    self?.onRetry(id)
                })
            }
            actions.append(UIAction(
                title: String(localized: "Copy", bundle: .module),
                image: UIImage(systemSymbol: .docOnDoc)
            ) { _ in
                UIPasteboard.general.string = message.plainText
            })
            if message.status == .failed, let id = message.outgoingId {
                actions.append(UIAction(
                    title: String(localized: "Delete", bundle: .module),
                    image: UIImage(systemSymbol: .trash),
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
    
    // Lift only the bubble, not the whole row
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

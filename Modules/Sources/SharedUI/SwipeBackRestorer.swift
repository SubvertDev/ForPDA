//
//  SwipeBackRestorer.swift
//  ForPDA
//

import SwiftUI
import UIKit

/// Restores the interactive pop (edge swipe-back) gesture on screens that
/// hide the system back button.
///
/// UIKit's built-in gesture delegate refuses to begin while the top item's
/// back button is hidden, so `navigationBarBackButtonHidden(true)` (used to
/// show a custom accent-colored chevron) also kills the edge swipe. This
/// zero-size view attaches to the screen, walks up to the owning
/// `UINavigationController` and hands the gesture a delegate that only
/// requires another view controller to pop. It re-asserts on every SwiftUI
/// update and window attachment in case UIKit takes the gesture back.
public struct SwipeBackRestorer: UIViewRepresentable {
    public init() {}

    public func makeUIView(context: Context) -> UIView {
        RestorerView(frame: .zero)
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        (uiView as? RestorerView)?.restore()
    }
}

private final class RestorerView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        restore()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restore()
    }

    fileprivate func restore() {
        var responder: UIResponder? = self
        while let current = responder, !(current is UINavigationController) {
            responder = current.next
        }
        guard let navigation = responder as? UINavigationController,
              let gesture = navigation.interactivePopGestureRecognizer else {
            return
        }
        gesture.isEnabled = true
        gesture.delegate = PopGestureGate.shared
    }
}

/// Replaces UINavigationController's own delegate on the pop gesture: UIKit
/// returns false there while no back button is visible. Same behavior as
/// UIKit otherwise — the swipe only begins when there is a screen to pop.
private final class PopGestureGate: NSObject, UIGestureRecognizerDelegate, @unchecked Sendable {
    static let shared = PopGestureGate()

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        var responder: UIResponder? = gestureRecognizer.view
        while let current = responder, !(current is UINavigationController) {
            responder = current.next
        }
        guard let navigation = responder as? UINavigationController else { return false }
        return navigation.viewControllers.count > 1
    }
}

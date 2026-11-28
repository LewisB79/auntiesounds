// SPDX-License-Identifier: GPL-3.0-or-later
// Input for the player's timeline: a focusable strip that turns Siri Remote swipes and clicks into scrubbing.
import SwiftUI
import UIKit

/// Focusable, invisible input layer for the timeline. SwiftUI draws the bar; this reports what the remote does:
/// swipes on the touch surface (as a fraction of the bar's width), clicks on the left or right of the clickpad,
/// a press to confirm, and Menu (which it only takes while there is something to cancel).
struct ScrubBar: UIViewRepresentable {
    var onFocusChange: (Bool) -> Void
    var onDrag: (CGFloat) -> Void
    var onStep: (Int) -> Void
    var onSelect: () -> Void
    /// Returns true when Menu cancelled a scrub, so it shouldn't also close the player.
    var onMenu: () -> Bool

    func makeUIView(context: Context) -> ScrubView { ScrubView() }
    func updateUIView(_ view: ScrubView, context: Context) { view.bar = self }

    final class ScrubView: UIView {
        var bar: ScrubBar?
        private var lastX: CGFloat = 0
        override init(frame: CGRect) {
            super.init(frame: frame)
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            addGestureRecognizer(pan)
            isAccessibilityElement = true
            accessibilityTraits = .adjustable
            accessibilityLabel = "Timeline"
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
        override var canBecomeFocused: Bool { true }

        override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
            super.didUpdateFocus(in: context, with: coordinator)
            bar?.onFocusChange(isFocused)
        }
        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            guard isFocused else { return }
            let x = pan.translation(in: self).x
            switch pan.state {
            case .began: lastX = x
            case .changed:
                bar?.onDrag((x - lastX) / max(bounds.width, 1)); lastX = x
            default: break
            }
        }
        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var handled = false
            for press in presses {
                switch press.type {
                case .select: bar?.onSelect(); handled = true
                case .leftArrow: bar?.onStep(-1); handled = true
                case .rightArrow: bar?.onStep(1); handled = true
                case .menu: handled = bar?.onMenu() ?? false
                default: break
                }
            }
            if handled { swallowed.formUnion(presses.map(\.type)) } else { super.pressesBegan(presses, with: event) }
        }
        /// Presses taken in pressesBegan must not reach the rest of the responder chain when they end either.
        private var swallowed = Set<UIPress.PressType>()
        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let mine = presses.filter { swallowed.contains($0.type) }
            swallowed.subtract(mine.map(\.type))
            let rest = presses.subtracting(mine)
            if !rest.isEmpty { super.pressesEnded(rest, with: event) }
        }
        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            swallowed.subtract(presses.map(\.type))
            super.pressesCancelled(presses, with: event)
        }
        // VoiceOver: swipe up/down on the focused timeline to step.
        override func accessibilityIncrement() { bar?.onStep(1) }
        override func accessibilityDecrement() { bar?.onStep(-1) }
    }
}

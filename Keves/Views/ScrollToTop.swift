import SwiftUI
import UIKit

extension View {
    /// Scrolls the screen's main scroll view to the top each time `trigger` changes, the way a
    /// tab bar does: at once, even mid-fling. Put it on the List or ScrollView itself.
    func scrollsToTop(on trigger: Int) -> some View {
        background(ScrollToTop(trigger: trigger))
    }
}

/// Finds the nearest tall vertical UIScrollView around it and moves it to the top.
private struct ScrollToTop: UIViewRepresentable {
    let trigger: Int

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isHidden = true
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard context.coordinator.last != trigger else { return }
        context.coordinator.last = trigger
        guard let scroll = Self.scrollView(near: view) else { return }
        let top = CGPoint(x: scroll.contentOffset.x, y: -scroll.adjustedContentInset.top)
        // Stops any fling first, then glides up.
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        scroll.setContentOffset(top, animated: true)
    }

    func makeCoordinator() -> Coordinator { Coordinator(last: trigger) }

    final class Coordinator {
        var last: Int
        init(last: Int) { self.last = last }
    }

    /// Walks up from the marker and searches each level for the screen's vertical scroller:
    /// the tallest one, so a horizontal strip like the week picker is passed over.
    private static func scrollView(near view: UIView) -> UIScrollView? {
        var level: UIView? = view.superview
        while let current = level {
            if let found = tallest(in: current), found.bounds.height > 200 { return found }
            level = current.superview
        }
        return nil
    }

    private static func tallest(in root: UIView) -> UIScrollView? {
        var best: UIScrollView?
        var queue = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scroll = view as? UIScrollView, !scroll.isHidden, scroll.window != nil,
               scroll.bounds.height > (best?.bounds.height ?? 0),
               scroll.contentSize.width <= scroll.bounds.width + 1 {
                best = scroll
                continue
            }
            queue.append(contentsOf: view.subviews)
        }
        return best
    }
}

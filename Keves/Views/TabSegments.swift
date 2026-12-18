import SwiftUI
import UIKit

/// The tabs as the system's segmented control, so pressing and sliding between them has the
/// system's own Liquid Glass lens, animation and feel. Tapping the open tab calls `reselect`.
struct TabSegments: UIViewRepresentable {
    @Binding var selection: Int
    let items: [(icon: String, title: String)]
    var reselect: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl()
        let config = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        for (i, item) in items.enumerated() {
            let image = UIImage(systemName: item.icon, withConfiguration: config)
            image?.accessibilityLabel = item.title
            control.insertSegment(with: image, at: i, animated: false)
        }
        control.selectedSegmentIndex = selection
        let accent = UIColor(named: "AccentColor") ?? .tintColor
        control.setTitleTextAttributes([.foregroundColor: accent], for: .selected)
        control.setTitleTextAttributes([.foregroundColor: UIColor.label], for: .normal)
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        // Watches for taps on the open tab without competing with the control's own touch handling.
        // A press with no wait, so the tap on the open tab is seen the moment the finger lifts.
        let tap = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pressed(_:)))
        tap.minimumPressDuration = 0
        tap.allowableMovement = 12
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = context.coordinator
        control.addGestureRecognizer(tap)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.parent = self
        if control.selectedSegmentIndex != selection {
            control.selectedSegmentIndex = selection
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 180, height: proposal.height ?? 52)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TabSegments
        private var lastChange = Date.distantPast

        init(_ parent: TabSegments) { self.parent = parent }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }

        @objc func changed(_ control: UISegmentedControl) {
            lastChange = .now
            parent.selection = control.selectedSegmentIndex
        }

        private var openAtDown = -1

        /// A tap that starts and ends on the tab that was already open.
        @objc func pressed(_ press: UILongPressGestureRecognizer) {
            guard let control = press.view as? UISegmentedControl, control.numberOfSegments > 0 else { return }
            let width = control.bounds.width / CGFloat(control.numberOfSegments)
            let touched = min(max(Int(press.location(in: control).x / width), 0), control.numberOfSegments - 1)
            switch press.state {
            case .began:
                openAtDown = control.selectedSegmentIndex
            case .ended:
                if touched == openAtDown && Date.now.timeIntervalSince(lastChange) > 0.3 { parent.reselect() }
                openAtDown = -1
            default:
                break
            }
        }
    }
}

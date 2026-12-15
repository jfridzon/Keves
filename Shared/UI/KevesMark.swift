import SwiftUI

/// The Keves lamb. Its fleece is a week: seven days, each as bright as it was
/// complete, joined like drops of liquid. Drawn in code so the app icon, the
/// About screen and the welcome screen share one exact geometry.
///
/// Coordinates are in a 1024 × 1024 icon space.
enum MarkGeometry {
    static let gap: CGFloat = 18
    static let dot: CGFloat = 132
    static var radius: CGFloat { dot / 2 }

    /// How complete each day looks at rest: random, not a ramp.
    static let rest: [Double] = [1, 0.6, 1, 0.8, 1, 0.45, 1]

    static let dots: [CGPoint] = {
        let pitch = dot + gap
        let rowStep = pitch * sqrt(3) / 2
        let x0: CGFloat = 150 - 8, y0: CGFloat = 404 - 30
        let top = (0..<4).map { CGPoint(x: x0 + radius + CGFloat($0) * pitch, y: y0 + radius) }
        let bottom = (0..<3).map { CGPoint(x: x0 + radius + pitch / 2 + CGFloat($0) * pitch, y: y0 + radius + rowStep) }
        return top + bottom
    }()

    /// Neighbours joined by a liquid neck: each row, and one parallel diagonal per bottom day.
    static let necks: [(Int, Int)] = [(0, 1), (1, 2), (2, 3), (4, 1), (5, 2), (6, 3)]
    static let neckSpread = 0.26

    static var headCenter: CGPoint { CGPoint(x: dots[3].x + 122, y: dots[3].y - 96) }

    static var head: Path { taper(r1: 68, r2: 44, length: 108, degrees: 54, at: headCenter) }
    static var ear: Path { taper(r1: 27, r2: 17, length: 80, degrees: 166, at: CGPoint(x: headCenter.x - 90, y: headCenter.y - 22)) }

    /// The head and ear, grown by one gap: everything behind them is cut back to this.
    static var headClearance: Path { grown(head) }
    static var earClearance: Path { grown(ear) }

    static let legWidth: CGFloat = 52
    static let legLength: CGFloat = 100
    static let legGap: CGFloat = 12
    static let legSpread = 0.75
    static var legs: [(dot: Int, path: Path, cap: CGPoint)] {
        [4, 6].map { i in
            let c = dots[i]
            let top = c.y + radius + legGap
            let rect = CGRect(x: c.x - legWidth / 2, y: top, width: legWidth, height: legLength)
            return (i, Path(roundedRect: rect, cornerRadius: legWidth / 2), CGPoint(x: c.x, y: top + legWidth / 2))
        }
    }

    /// The area the mark actually covers inside the 1024 square (most of the square is empty).
    static let bounds: CGRect = {
        var all = Path()
        for c in dots { all.addPath(circle(c, radius)) }
        for leg in legs { all.addPath(leg.path) }
        all.addPath(head)
        all.addPath(ear)
        return all.boundingRect
    }()

    static var aspectRatio: CGFloat { bounds.width / bounds.height }

    /// Seven levels that breathe in a seamless loop (same value and slope at 0 and `period`).
    static let waveOrder = [2, 5, 0, 3, 6, 1, 4]
    static let wavePeriod = 4.4

    static func wave(at t: Double, floor: Double = 0.22, lowShare: Double = 0.36, ceiling: Double = 0.85) -> [Double] {
        rest.enumerated().map { i, target in
            let slot = Double(waveOrder.firstIndex(of: i) ?? 0)
            let phase = (slot / Double(waveOrder.count)) * 2 * .pi
            let wave = 0.5 + 0.5 * sin(2 * .pi * (t / wavePeriod) - phase)
            let low = max(floor, target * lowShare)
            let high = min(1.0, max(target, ceiling))
            return low + (high - low) * wave
        }
    }

    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    static func grown(_ path: Path) -> Path {
        path.union(path.strokedPath(StrokeStyle(lineWidth: 2 * gap, lineJoin: .round)))
    }

    /// The hull of two circles: a rounded taper pointing along `degrees`.
    static func taper(r1: CGFloat, r2: CGFloat, length: CGFloat, degrees: Double, at origin: CGPoint) -> Path {
        let a = acos((r1 - r2) / length)
        let p = { (cx: CGFloat, r: CGFloat, s: CGFloat) in CGPoint(x: cx + r * cos(a), y: s * r * sin(a)) }
        var quad = Path()
        quad.addLines([p(0, r1, -1), p(length, r2, -1), p(length, r2, 1), p(0, r1, 1)])
        quad.closeSubpath()
        let local = circle(.zero, r1).union(circle(CGPoint(x: length, y: 0), r2)).union(quad)
        let t = CGAffineTransform(translationX: origin.x, y: origin.y).rotated(by: degrees * .pi / 180)
        return local.applying(t)
    }

    /// A liquid neck between two circles (after the metaball construction by Varun Vachhar).
    /// Only the part outside both circles matters, so the ends are closed with straight chords.
    static func neck(_ c1: CGPoint, _ r1: CGFloat, _ c2: CGPoint, _ r2: CGFloat, spread v: Double, handle: Double = 2.4) -> Path {
        let d = hypot(c2.x - c1.x, c2.y - c1.y)
        guard d > abs(r1 - r2) else { return Path() }
        var u1 = 0.0, u2 = 0.0
        if d < r1 + r2 {
            u1 = acos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d))
            u2 = acos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d))
        }
        let angle = atan2(c2.y - c1.y, c2.x - c1.x)
        let spread = acos((r1 - r2) / d)
        let a1 = angle + u1 + (spread - u1) * v
        let a2 = angle - u1 - (spread - u1) * v
        let a3 = angle + .pi - u2 - (.pi - u2 - spread) * v
        let a4 = angle - .pi + u2 + (.pi - u2 - spread) * v
        func vec(_ c: CGPoint, _ a: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a)) }
        let p1 = vec(c1, a1, r1), p2 = vec(c1, a2, r1), p3 = vec(c2, a3, r2), p4 = vec(c2, a4, r2)
        let total = r1 + r2
        let d2 = min(v * handle, hypot(p3.x - p1.x, p3.y - p1.y) / total) * min(1, d * 2 / total)
        let h1 = vec(p1, a1 - .pi / 2, r1 * d2), h2 = vec(p2, a2 + .pi / 2, r1 * d2)
        let h3 = vec(p3, a3 + .pi / 2, r2 * d2), h4 = vec(p4, a4 - .pi / 2, r2 * d2)
        var path = Path()
        path.move(to: p1)
        path.addCurve(to: p3, control1: h1, control2: h3)
        path.addLine(to: p4)
        path.addCurve(to: p2, control1: h4, control2: h2)
        path.closeSubpath()
        return path
    }

    /// Draws the mark into a context already scaled to icon space.
    /// Each brightness is filled once, as one shape: a day and the necks that share
    /// its brightness merge without seams.
    static func draw(in context: inout GraphicsContext, levels: [Double], color: Color) {
        let r = radius
        var shapes: [Double: Path] = [:]
        func add(_ path: Path, _ level: Double) { shapes[level] = (shapes[level] ?? Path()).union(path) }
        for (i, c) in dots.enumerated() { add(circle(c, r), levels[i]) }
        for (a, b) in necks {
            let level = min(levels[a], levels[b])
            var path = neck(dots[a], r, dots[b], r, spread: neckSpread)
            // A brighter day covers the end of the neck; trim it just inside that day's edge.
            for i in [a, b] where levels[i] > level { path = path.subtracting(circle(dots[i], r - 0.5)) }
            add(path, level)
        }
        for leg in legs {
            add(leg.path.union(neck(dots[leg.dot], r, leg.cap, legWidth / 2, spread: legSpread)), 1)
        }
        context.drawLayer { body in
            body.clip(to: headClearance.union(earClearance), options: .inverse)
            for level in shapes.keys.sorted() {
                body.fill(shapes[level]!, with: .color(color.opacity(level)))
            }
        }
        context.drawLayer { e in
            e.clip(to: headClearance, options: .inverse)
            e.fill(ear, with: .color(color))
        }
        context.fill(head, with: .color(color))
    }
}

/// The mark alone, in any color. With `cropped`, the lamb fills the frame
/// instead of sitting inside the icon's empty square.
struct KevesMark: View {
    var levels: [Double] = MarkGeometry.rest
    var color: Color = .white
    var cropped = false

    var body: some View {
        Canvas { context, size in
            let area = cropped ? MarkGeometry.bounds : CGRect(x: 0, y: 0, width: 1024, height: 1024)
            let s = min(size.width / area.width, size.height / area.height)
            context.translateBy(x: (size.width - area.width * s) / 2, y: (size.height - area.height * s) / 2)
            context.scaleBy(x: s, y: s)
            context.translateBy(x: -area.minX, y: -area.minY)
            MarkGeometry.draw(in: &context, levels: levels, color: color)
        }
    }
}

enum Brand {
    /// The icon gradient. The app's accent is a calmer step of the same green.
    static let top = Color(red: 0.204, green: 0.753, blue: 0.541)
    static let bottom = Color(red: 0.059, green: 0.478, blue: 0.333)
}

/// The app icon as a view. With `animated`, the seven days breathe in a smooth,
/// seamless continuous loop. Tap to shift the phase.
struct KevesIcon: View {
    var size: CGFloat = 96
    var animated = false
    var levelsOverride: [Double]? = nil
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: !animated || reduceMotion || levelsOverride != nil)) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            icon(levels: levelsOverride ?? (animated && !reduceMotion ? MarkGeometry.wave(at: t) : MarkGeometry.rest))
        }
        .frame(width: size, height: size)
        .onTapGesture {
            if animated && !reduceMotion && levelsOverride == nil {
                start = .now
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Keves")
    }

    private func icon(levels: [Double]) -> some View {
        ZStack {
            LinearGradient(colors: [Brand.top, Brand.bottom], startPoint: .top, endPoint: .bottom)
            KevesMark(levels: levels)
        }
        .clipShape(.rect(cornerRadius: size * 0.2237, style: .continuous))
    }
}

/// The green lamb alone (no background), cropped to its own shape and breathing
/// in the same seamless loop, for the top of each tab.
struct KevesLogoLoop: View {
    /// Height of the lamb itself; the width follows its shape.
    var height: CGFloat = 40
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            KevesMark(levels: reduceMotion ? MarkGeometry.rest : MarkGeometry.wave(at: t, floor: 0.25, lowShare: 0.38, ceiling: 0.88),
                      color: .accentColor, cropped: true)
        }
        .frame(width: height * MarkGeometry.aspectRatio, height: height)
        .accessibilityElement()
        .accessibilityLabel("Keves")
    }
}

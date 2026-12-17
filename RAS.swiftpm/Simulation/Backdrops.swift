import SwiftUI

// ==========================================================================
// Stage backdrops. Purely decorative, kept faint, no touches.
//
//   WaveBackdrop    — every phase except Isotopes: two soft ribbons of
//                     flowing sine lines drifting across the stage.
//   NetworkBackdrop — Isotopes: a slowly turning 3D constellation of nodes
//                     whose links form and break as they drift.
//
// Both redraw at ~30fps; the motion is slow, so that is plenty and leaves
// frame time for the phase on top.
// ==========================================================================

private struct FadeIn: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear {
                withAnimation(.easeIn(duration: 1.6)) { shown = true }
            }
    }
}

// ---- waves ---------------------------------------------------------------------

private struct Ribbon {
    let y: Double       // fractions of the stage height
    let spread: Double
    let amp: Double
    let k1: Double
    let k2: Double
    let speed: Double   // rad/s
    let alpha: Double
}

private let ribbons = [
    Ribbon(y: 0.76, spread: 0.14, amp: 0.07, k1: 2.2, k2: 5.1, speed: 0.35, alpha: 1),
    Ribbon(y: 0.22, spread: 0.1, amp: 0.05, k1: 1.6, k2: 4.3, speed: -0.25, alpha: 0.75),
]

struct WaveBackdrop: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { ctx, size in
                WaveBackdrop.draw(&ctx, w: Double(size.width), h: Double(size.height), t: simTime(timeline.date))
            }
        }
        .modifier(FadeIn())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func draw(_ ctx: inout GraphicsContext, w: Double, h: Double, t: Double) {
        guard w > 0, h > 0 else { return }
        let green = RGB.green
        let lines = 18
        let step = 8.0
        ctx.blendMode = .plusLighter

        // One colour, fading out at both screen edges.
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(stops: [
                .init(color: green.color(0), location: 0),
                .init(color: green.color(1), location: 0.15),
                .init(color: green.color(1), location: 0.85),
                .init(color: green.color(0), location: 1),
            ]),
            startPoint: CGPoint(0, 0), endPoint: CGPoint(w, 0))
        let style = StrokeStyle(lineWidth: 1.2, lineJoin: .round)

        for r in ribbons {
            let baseY = h * (r.y + 0.03 * sin(t * 0.1 + r.k1))
            for i in 0..<lines {
                let f = Double(i) / Double(lines - 1) - 0.5 // -0.5 … 0.5 across the ribbon
                // Brightest down the middle of the ribbon.
                ctx.opacity = (0.06 + 0.2 * (1 - pow(2 * f, 2))) * r.alpha
                var path = Path()
                var x = 0.0
                while x <= w + step {
                    let u = x / w
                    // Lines bunch and fan as the ribbon travels.
                    let fan = 0.55 + 0.45 * sin(u * 3.1 + t * 0.23 + r.k1)
                    let y = baseY
                        + f * h * r.spread * 2 * fan
                        + h * r.amp * sin(u * Double.pi * r.k1 + t * r.speed * 2 + f * 1.4)
                        + h * r.amp * 0.45 * sin(u * Double.pi * r.k2 - t * r.speed * 1.3 + f * 3 + TAU * 0.1)
                    if x == 0 { path.move(to: CGPoint(x, y)) } else { path.addLine(to: CGPoint(x, y)) }
                    x += step
                }
                ctx.stroke(path, with: shading, style: style)
            }
        }
        ctx.opacity = 1
    }
}

// ---- node network ------------------------------------------------------------------

// Neon spread: pink, orange, yellow, green, cyan, blue, purple, red.
private let netPalette: [RGB] = ["FF3DA8", "FF8800", "FFD23F", "00C882", "00D4FF", "0099FF", "AA44FF", "FF4444"].map { RGB($0) }

// Real gamma-line energies (Cs-137, Co-60, I-131, K-40, Am-241, Bi-214).
private let hubLabels = ["661.7 keV", "1332.5 keV", "364.5 keV", "1460.8 keV", "59.5 keV", "609.3 keV"]

private let hubCount = 6
private let nodesPerHub = 14
private let freeNodes = 22
private let linkReach = 0.56   // node <-> node, world units (the cloud spans about -1…1)
private let hubReach = 1.45    // how far a hub fans out
private let netSpin = 0.05     // rad/s the cloud turns about the vertical axis
private let netTilt = 0.32     // look slightly down so the floor grid reads in depth
private let camDistance = 4.0
private let floorY = 1.0
private let sparkEvery = 0.14  // s between new growing links
private let maxSparks = 44
private let sparkHold = 1.4
private let sparkFade = 1.1
private let linkLevels = 8     // link alphas quantised so they batch into a few strokes

private enum NodeKind { case hub, node, star }

private final class NetNode {
    let hx: Double
    let hy: Double
    let hz: Double
    var x: Double
    var y: Double
    var z: Double
    let ci: Int
    let kind: NodeKind
    let square: Bool
    let amp: Double
    let f: [Double]
    let ph: [Double]
    let tw: Double
    let size: Double
    var label: String?
    // Screen-space, refreshed every frame.
    var sx = 0.0
    var sy = 0.0
    var p = 1.0
    var fade = 1.0

    var rgb: RGB { netPalette[ci] }

    init(_ x: Double, _ y: Double, _ z: Double, ci: Int, kind: NodeKind) {
        let hub = kind == .hub
        hx = x
        hy = y
        hz = z
        self.x = x
        self.y = y
        self.z = z
        self.ci = ci
        self.kind = kind
        square = hub || Double.random(in: 0..<1) < 0.55
        amp = hub ? 0.07 : Double.random(in: 0.08..<0.17)
        f = [Double.random(in: 0.18..<0.42), Double.random(in: 0.16..<0.38), Double.random(in: 0.18..<0.42)]
        ph = [Double.random(in: 0..<TAU), Double.random(in: 0..<TAU), Double.random(in: 0..<TAU)]
        tw = Double.random(in: 0.6..<1.8)
        size = hub ? 1 : Double.random(in: 0.6..<1)
    }
}

private struct Spark {
    let a: NetNode
    let b: NetNode
    let born: Double
    let grow: Double
}

private final class NetScene {
    var nodes: [NetNode] = []
    var linkable: [NetNode] = []
    var hubs: [NetNode] = []
    var sparks: [Spark] = []
    var lastSpark: Double?

    init() {
        // Cheap ~N(0, 1).
        func gauss() -> Double {
            (Double.random(in: 0..<1) + Double.random(in: 0..<1) + Double.random(in: 0..<1) - 1.5) / 0.5
        }
        for h in 0..<hubCount {
            let ang = Double(h) / Double(hubCount) * TAU + Double.random(in: -0.25..<0.25)
            let r = Double.random(in: 0.5..<0.85)
            let ci = (h * 3) % netPalette.count
            let hub = NetNode(cos(ang) * r, Double.random(in: -0.6..<0.55), sin(ang) * r, ci: ci, kind: .hub)
            hub.label = hubLabels[h % hubLabels.count]
            nodes.append(hub)

            // A loose cluster round the hub, mostly its colour with a neighbour mixed in.
            for _ in 0..<nodesPerHub {
                let nci = Double.random(in: 0..<1) < 0.7 ? ci : (ci + 1) % netPalette.count
                let n = NetNode(hub.hx + gauss() * 0.26, hub.hy + gauss() * 0.26, hub.hz + gauss() * 0.26,
                                ci: nci, kind: .node)
                if n.square && Double.random(in: 0..<1) < 0.3 {
                    n.label = String(format: "%.2f", Double.random(in: 0.5..<40))
                }
                nodes.append(n)
            }
        }
        // Stragglers across the whole volume; every third is a twinkling "+".
        for i in 0..<freeNodes {
            nodes.append(NetNode(Double.random(in: -1.25..<1.25), Double.random(in: -0.9..<0.85),
                                 Double.random(in: -1.25..<1.25),
                                 ci: i % netPalette.count, kind: i % 3 == 0 ? .star : .node))
        }
        linkable = nodes.filter { $0.kind != .star }
        hubs = nodes.filter { $0.kind == .hub }
    }

    func spawnSpark(_ born: Double) {
        guard !linkable.isEmpty, !hubs.isEmpty else { return }
        let a = Double.random(in: 0..<1) < 0.45 ? hubs.randomElement()! : linkable.randomElement()!
        for _ in 0..<8 {
            let b = linkable.randomElement()!
            if b === a { continue }
            let d = distance(a, b)
            if d > 0.25 && d < 1.5 {
                sparks.append(Spark(a: a, b: b, born: born, grow: 0.45 + d * 0.5))
                return
            }
        }
    }
}

private func distance(_ a: NetNode, _ b: NetNode) -> Double {
    let dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z
    return sqrt(dx * dx + dy * dy + dz * dz)
}

struct NetworkBackdrop: View {
    @State private var scene = NetScene()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { ctx, size in
                NetworkBackdrop.draw(&ctx, scene: scene, now: simTime(timeline.date),
                                     w: Double(size.width), h: Double(size.height))
            }
        }
        .modifier(FadeIn())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate static func draw(_ ctx: inout GraphicsContext, scene: NetScene, now: Double, w: Double, h: Double) {
        guard w > 0, h > 0 else { return }
        let k = clamp(min(w, h) / 820, 0.8, 1.6)
        let cx = w / 2
        let cy = h * 0.46
        let spanX = w * 0.42
        let spanY = h * 0.6

        let rot = now * netSpin
        let cosA = cos(rot), sinA = sin(rot)
        let cosT = cos(netTilt), sinT = sin(netTilt)
        func project(_ x: Double, _ y: Double, _ z: Double) -> (sx: Double, sy: Double, p: Double) {
            let x1 = x * cosA - z * sinA
            let z1 = x * sinA + z * cosA
            let y2 = y * cosT - z1 * sinT
            let z2 = y * sinT + z1 * cosT
            let p = camDistance / (camDistance + z2)
            return (cx + x1 * p * spanX, cy + y2 * p * spanY, p)
        }

        // --- move + project every node ---
        for n in scene.nodes {
            n.x = n.hx + n.amp * (sin(now * n.f[0] + n.ph[0]) * 0.7 + sin(now * n.f[0] * 2.3 + n.ph[1]) * 0.3)
            n.y = n.hy + n.amp * (sin(now * n.f[1] + n.ph[1]) * 0.7 + sin(now * n.f[1] * 1.9 + n.ph[2]) * 0.3)
            n.z = n.hz + n.amp * (sin(now * n.f[2] + n.ph[2]) * 0.7 + sin(now * n.f[2] * 2.1 + n.ph[0]) * 0.3)
            let pr = project(n.x, n.y, n.z)
            n.sx = pr.sx
            n.sy = pr.sy
            n.p = pr.p
            // Nearer nodes are brighter; the far side of the cloud dims.
            n.fade = clamp((n.p - 0.5) / 0.55, 0.3, 1)
        }

        ctx.blendMode = .normal

        // --- faint perspective floor grid, turning with the cloud ---
        var floorGrid = Path()
        var v = -1.6
        while v <= 1.601 {
            let a1 = project(v, floorY, -1.6), b1 = project(v, floorY, 1.6)
            floorGrid.move(to: CGPoint(a1.sx, a1.sy))
            floorGrid.addLine(to: CGPoint(b1.sx, b1.sy))
            let a2 = project(-1.6, floorY, v), b2 = project(1.6, floorY, v)
            floorGrid.move(to: CGPoint(a2.sx, a2.sy))
            floorGrid.addLine(to: CGPoint(b2.sx, b2.sy))
            v += 0.4
        }
        ctx.stroke(floorGrid, with: .color(Color(red: 170 / 255, green: 195 / 255, blue: 1, opacity: 0.055)), lineWidth: 1)

        // Everything glowing from here on adds light, so crossings bloom.
        ctx.blendMode = .plusLighter

        // --- proximity links: appear and break as nodes drift ---
        // One path per (colour, alpha level, hub-or-not) group.
        var batches = Array(repeating: Path(), count: netPalette.count * linkLevels * 2)
        var used = Array(repeating: false, count: batches.count)
        let linkable = scene.linkable
        for i in 0..<linkable.count {
            let a = linkable[i]
            for j in (i + 1)..<max(i + 1, linkable.count) {
                let b = linkable[j]
                let hubLink = a.kind == .hub || b.kind == .hub
                let reach = hubLink ? hubReach : linkReach
                let d = distance(a, b)
                if d >= reach { continue }
                // Hubs fall off gently so their fans reach right across the cloud.
                let strength = pow(1 - d / reach, hubLink ? 0.9 : 1.3) * min(a.fade, b.fade)
                let level = min(linkLevels - 1, Int(floor(strength * Double(linkLevels))))
                if level == 0 && strength < 0.03 { continue }
                let src = a.kind == .hub ? a : (b.kind == .hub ? b : a)
                let key = (src.ci * linkLevels + level) * 2 + (hubLink ? 1 : 0)
                batches[key].move(to: CGPoint(a.sx, a.sy))
                batches[key].addLine(to: CGPoint(b.sx, b.sy))
                used[key] = true
            }
        }
        for key in 0..<batches.count where used[key] {
            let hubLink = key % 2 == 1
            let level = (key / 2) % linkLevels
            let ci = key / 2 / linkLevels
            let alpha = (Double(level) + 0.5) / Double(linkLevels) * (hubLink ? 0.5 : 0.45)
            ctx.stroke(batches[key], with: .color(netPalette[ci].color(alpha)),
                       style: StrokeStyle(lineWidth: CGFloat((hubLink ? 1.1 : 0.9) * k), lineCap: .round))
        }

        // --- sparks: a new link grows node -> node, holds, fades ---
        if scene.lastSpark == nil || now - (scene.lastSpark ?? now) > 2 { scene.lastSpark = now }
        while let last = scene.lastSpark, now - last >= sparkEvery {
            scene.lastSpark = last + sparkEvery
            if scene.sparks.count < maxSparks { scene.spawnSpark(last + sparkEvery) }
        }
        scene.sparks.removeAll { now - $0.born > $0.grow + sparkHold + sparkFade }
        for s in scene.sparks {
            let age = now - s.born
            let g = easeOut3(min(1, age / s.grow))
            let life = age < s.grow + sparkHold ? 1 : 1 - (age - s.grow - sparkHold) / sparkFade
            let alpha = life * clamp(0.35 + min(s.a.fade, s.b.fade), 0, 1) * 0.8
            let tipX = s.a.sx + (s.b.sx - s.a.sx) * g
            let tipY = s.a.sy + (s.b.sy - s.a.sy) * g
            var line = Path()
            line.move(to: CGPoint(s.a.sx, s.a.sy))
            line.addLine(to: CGPoint(tipX, tipY))
            ctx.stroke(line, with: .linearGradient(
                Gradient(colors: [s.a.rgb.color(alpha), s.b.rgb.color(alpha)]),
                startPoint: CGPoint(s.a.sx, s.a.sy), endPoint: CGPoint(tipX, tipY)),
                       style: StrokeStyle(lineWidth: CGFloat(1.4 * k), lineCap: .round))
            // A bright head while the link is still reaching out.
            if g < 1 { ctx.glow(s.b.rgb, tipX, tipY, 9 * k, alpha) }
        }

        // --- nodes ---
        for n in scene.nodes {
            let hub = n.kind == .hub
            let twinkle = 0.7 + 0.3 * sin(now * n.tw * 2 + n.ph[0])
            let alpha = n.fade * twinkle
            let scale = k * n.p * n.size

            if n.kind == .star {
                let arm = 4 * scale
                var plus = Path()
                plus.move(to: CGPoint(n.sx - arm, n.sy))
                plus.addLine(to: CGPoint(n.sx + arm, n.sy))
                plus.move(to: CGPoint(n.sx, n.sy - arm))
                plus.addLine(to: CGPoint(n.sx, n.sy + arm))
                ctx.stroke(plus, with: .color(Color(red: 225 / 255, green: 238 / 255, blue: 1, opacity: alpha * 0.8)),
                           lineWidth: 1)
                continue
            }

            ctx.glow(n.rgb, n.sx, n.sy, (hub ? 34 : 12) * scale, alpha)

            if n.square {
                let s = (hub ? 6 : 3.2) * scale
                ctx.stroke(Path(CGRect(x: n.sx - s, y: n.sy - s, width: s * 2, height: s * 2)),
                           with: .color(n.rgb.color(min(1, alpha * 1.15))), lineWidth: hub ? 1.4 : 1)
            } else {
                ctx.fill(circle(n.sx, n.sy, 1.8 * scale), with: .color(n.rgb.color(alpha)))
            }

            if hub {
                ctx.fill(circle(n.sx, n.sy, 2.2 * scale), with: .color(Color.white.opacity(0.85 * alpha)))
            }
        }

        // --- tiny readouts beside hubs and a few nodes ---
        ctx.blendMode = .normal
        for n in scene.nodes {
            guard let label = n.label else { continue }
            let hub = n.kind == .hub
            let s = (hub ? 6 : 3.2) * k * n.p * n.size
            ctx.text(label, n.sx + s + 4, n.sy - s - 2, size: (9 * k).rounded(),
                     color: n.rgb.color((hub ? 0.8 : 0.45) * n.fade), anchor: .bottomLeading)
        }
    }
}

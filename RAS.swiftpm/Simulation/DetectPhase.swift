import SwiftUI

// ==========================================================================
// Detect Phase — radar scope with a phosphor-trail sweep (RadarCanvas).
//
// Contact points are randomised on every visit and flicker at random,
// rather than only lighting up when the sweep passes. On top of that they
// flare and throw a ping ring as the sweep crosses them, get target
// brackets while bright, and carry their label and range. Dressing: a
// compass bezel with bearing ticks, a fading sweep wedge, CRT static, and
// corner readouts (bearing, range, contact count, threat).
// ==========================================================================

private let radarLabels = ["TRACE", "MOD", "HIGH"]
private let sweepSpeed = 70.0   // deg/sec
private let wedgeDeg = 80.0     // deg of fading trail behind the sweep line
private let rangeKm = 2.0       // outer ring

struct RadarContact {
    let angle: Double
    let distFrac: Double
    let label: String
    let seed: Double

    static func random() -> [RadarContact] {
        let count = Int.random(in: 4...6)
        return (0..<count).map { _ in
            RadarContact(
                angle: Double.random(in: 0..<360),
                distFrac: Double.random(in: 0.32..<0.92),
                label: radarLabels.randomElement() ?? "TRACE",
                seed: Double.random(in: 0..<1000)
            )
        }
    }
}

// Stepped pseudo-random in [0,1) — contacts flicker in sudden little jumps
// rather than a smooth pulse.
private func flickerValue(_ time: Double, _ seed: Double, interval: Double = 0.12) -> Double {
    let slice = floor(time / interval)
    let x = slice * 12.9898 + seed * 78.233
    let v = sin(x) * 43758.5453
    return v - floor(v)
}

private func radarColor(_ label: String) -> RGB {
    label == "HIGH" ? .red : label == "MOD" ? .orange : .green
}

struct RadarCanvas: View {
    @State private var contacts = RadarContact.random()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                RadarCanvas.draw(&ctx, S: Double(size.width), t: simTime(timeline.date), contacts: contacts)
            }
        }
    }

    static func draw(_ ctx: inout GraphicsContext, S: Double, t: Double, contacts: [RadarContact]) {
        guard S > 0 else { return }
        let green = RGB.green
        let k = max(0.7, S / 420)
        let cx = S / 2
        let cy = S / 2
        let R = S * 0.4
        let sweepDeg = (t * sweepSpeed).truncatingRemainder(dividingBy: 360)
        let sweep = sweepDeg * D2R
        let center = CGPoint(cx, cy)

        ctx.blendMode = .normal

        // --- bezel ---
        let bezel = circle(cx, cy, R * 1.17)
        ctx.fill(bezel, with: .radialGradient(
            Gradient(colors: [Color(hex: "0C1D16"), Color(hex: "050D0A")]),
            center: center, startRadius: CGFloat(R), endRadius: CGFloat(R * 1.17)))
        ctx.stroke(bezel, with: .color(green.color(0.22)), lineWidth: 1)

        // Bearing ticks (0° = north, clockwise) and labels every 30°.
        var ticks = Path()
        for deg in stride(from: 0, to: 360, by: 5) {
            let a = Double(deg - 90) * D2R
            let len = deg % 30 == 0 ? 9 * k : deg % 10 == 0 ? 5.5 * k : 3 * k
            ticks.move(to: CGPoint(cx + cos(a) * (R + 2), cy + sin(a) * (R + 2)))
            ticks.addLine(to: CGPoint(cx + cos(a) * (R + 2 + len), cy + sin(a) * (R + 2 + len)))
        }
        ctx.stroke(ticks, with: .color(green.color(0.45)), lineWidth: 1)
        for deg in stride(from: 0, to: 360, by: 30) {
            let a = Double(deg - 90) * D2R
            let lr = R * 1.115
            ctx.text(String(format: "%03d", deg), cx + cos(a) * lr, cy + sin(a) * lr,
                     size: 8.5 * k, color: green.color(0.6), anchor: .center)
        }

        // --- scope disc ---
        let disc = circle(cx, cy, R)
        ctx.fill(disc, with: .radialGradient(
            Gradient(colors: [Color(hex: "0B2A1A"), Color(hex: "03100A")]),
            center: center, startRadius: 0, endRadius: CGFloat(R)))

        var scope = ctx
        scope.clip(to: disc)

        // Range rings (solid on the halves, dashed between) + labels.
        for f in [0.25, 0.5, 0.75, 1.0] {
            let solid = f == 0.5 || f == 1.0
            scope.stroke(circle(cx, cy, R * f), with: .color(green.color(solid ? 0.22 : 0.14)),
                         style: StrokeStyle(lineWidth: 1, dash: solid ? [] : [CGFloat(3 * k), CGFloat(5 * k)]))
            let a = -70 * D2R
            scope.text(String(format: "%.1f", rangeKm * f), cx + cos(a) * R * f + 3, cy + sin(a) * R * f,
                       size: 8 * k, color: green.color(0.4))
        }

        // Spokes, with the cardinal crosshair a touch brighter.
        for deg in stride(from: 0, to: 360, by: 30) {
            let a = Double(deg) * D2R
            scope.line(cx, cy, cx + cos(a) * R, cy + sin(a) * R, green.color(deg % 90 == 0 ? 0.16 : 0.07), 1)
        }

        // CRT static.
        for _ in 0..<46 {
            let a = Double.random(in: 0..<TAU)
            let r = sqrt(Double.random(in: 0..<1)) * R
            scope.fill(Path(CGRect(x: cx + cos(a) * r, y: cy + sin(a) * r, width: 1.2, height: 1.2)),
                       with: .color(green.color(0.05 + Double.random(in: 0..<0.18))))
        }

        // --- sweep: a fading wedge behind a bright leading edge ---
        scope.blendMode = .plusLighter
        let f = wedgeDeg / 360
        scope.fill(Path(CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2)), with: .conicGradient(
            Gradient(stops: [
                .init(color: green.color(0), location: 0),
                .init(color: green.color(0.07), location: f * 0.6),
                .init(color: green.color(0.42), location: f),
                .init(color: green.color(0), location: min(1, f + 0.001)),
                .init(color: green.color(0), location: 1),
            ]),
            center: center, angle: .radians(sweep - wedgeDeg * D2R)))
        let ex = cx + cos(sweep) * R
        let ey = cy + sin(sweep) * R
        var edge = Path()
        edge.move(to: center)
        edge.addLine(to: CGPoint(ex, ey))
        scope.stroke(edge, with: .color(green.color(0.18)), style: StrokeStyle(lineWidth: CGFloat(6 * k), lineCap: .round))
        scope.stroke(edge, with: .color(green.color(0.95)), style: StrokeStyle(lineWidth: CGFloat(1.6 * k), lineCap: .round))

        // --- contacts ---
        var threat: String?
        for c in contacts {
            let color = radarColor(c.label)
            let flicker = flickerValue(t, c.seed)
            // Degrees since the sweep last passed this bearing.
            let behind = ((sweepDeg - c.angle).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            let flare = behind < 180 ? exp(-behind / 40) : 0
            let brightness = max(0.25 + flicker * 0.75, flare)
            let rad = c.angle * D2R
            let r = R * c.distFrac
            let x = cx + cos(rad) * r
            let y = cy + sin(rad) * r

            scope.glow(color, x, y, (10 + 14 * brightness) * k, 0.3 + 0.7 * brightness)

            // Ping ring thrown as the sweep crosses.
            if behind < 50 {
                scope.stroke(circle(x, y, (4 + behind * 0.55) * k),
                             with: .color(color.color(0.75 * (1 - behind / 50))), lineWidth: 1.2)
            }

            scope.fill(circle(x, y, 3.4 * k), with: .color(color.color(brightness)))
            scope.fill(circle(x, y, 1.2 * k), with: .color(Color.white.opacity(0.8 * brightness)))

            // Target brackets while it is lit up.
            if flicker > 0.55 || flare > 0.5 {
                let b = 9 * k
                let arm = 4 * k
                var brackets = Path()
                for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)] {
                    brackets.move(to: CGPoint(x + sx * b, y + sy * (b - arm)))
                    brackets.addLine(to: CGPoint(x + sx * b, y + sy * b))
                    brackets.addLine(to: CGPoint(x + sx * (b - arm), y + sy * b))
                }
                scope.stroke(brackets, with: .color(color.color(0.75)), lineWidth: 1.2)
            }

            // Label + range, flipped to the left near the right-hand rim,
            // on a dark backing so it stays readable over rings and labels.
            let left = x > cx + R * 0.45
            let tag = "\(c.label) \(String(format: "%.1f", c.distFrac * rangeKm))km"
            let tx = x + (left ? -14 : 14) * k
            let ty = y - 8 * k
            let resolved = scope.resolve(
                Text(tag).font(.system(size: CGFloat(9 * k), weight: .semibold, design: .monospaced))
                    .foregroundColor(color.color(0.35 + 0.6 * brightness)))
            let tw = Double(resolved.measure(in: CGSize(width: 400, height: 100)).width)
            var plain = scope
            plain.blendMode = .normal
            plain.fill(Path(CGRect(x: left ? tx - tw - 3 : tx - 3, y: ty - 6 * k, width: tw + 6, height: 12 * k)),
                       with: .color(Color(red: 3 / 255, green: 16 / 255, blue: 10 / 255, opacity: 0.75)))
            plain.draw(resolved, at: CGPoint(tx, ty), anchor: left ? .trailing : .leading)

            if let current = threat {
                if (radarLabels.firstIndex(of: c.label) ?? 0) > (radarLabels.firstIndex(of: current) ?? 0) {
                    threat = c.label
                }
            } else {
                threat = c.label
            }
        }

        // --- centre emitter ---
        let pulse = (t * 0.8).truncatingRemainder(dividingBy: 1)
        scope.stroke(circle(cx, cy, pulse * R * 0.28), with: .color(green.color(0.5 * (1 - pulse))), lineWidth: 1)
        scope.glow(green, cx, cy, 14 * k, 0.6)
        scope.fill(circle(cx, cy, 2.6 * k), with: .color(green.color(1)))

        // Outer rim, unclipped.
        ctx.stroke(disc, with: .color(green.color(0.5)), lineWidth: 1.5)

        // --- corner readouts ---
        let bearing = Int(floor((sweepDeg + 90).truncatingRemainder(dividingBy: 360)))
        let pad = 6 * k
        let hud = ctx
        func corner(_ label: String, _ value: String, _ x: Double, _ y: Double, right: Bool, _ color: RGB = .green) {
            let anchor: UnitPoint = right ? .topTrailing : .topLeading
            hud.text(label, x, y, size: 8.5 * k, color: green.color(0.45), anchor: anchor)
            hud.text(value, x, y + 12 * k, size: 12 * k, weight: .bold, color: color.color(0.9), anchor: anchor)
        }
        corner("BRG", "\(String(format: "%03d", bearing))°", pad, pad, right: false)
        corner("RANGE", "\(String(format: "%.1f", rangeKm)) km", S - pad, pad, right: true)
        corner("CONTACTS", "\(contacts.count)", pad, S - pad - 26 * k, right: false)
        corner("THREAT", threat ?? "—", S - pad, S - pad - 26 * k, right: true, threat.map(radarColor) ?? .green)
    }
}

// Detect Phase — radar + status text.
struct DetectPhaseView: View {
    let stage: CGSize

    var body: some View {
        let size = max(200, min(420, stage.width, stage.height - 50))
        VStack(spacing: 16) {
            RadarCanvas()
                .frame(width: size, height: size)
            Text("SCANNING FOR RADIATION SOURCE…")
                .font(.ras(20, .bold))
                .tracking(3)
                .foregroundStyle(Color.rasGreen)
                .neonGlow(.rasGreen)
                .multilineTextAlignment(.center)
        }
        .phaseIn()
    }
}

import SwiftUI

// ==========================================================================
// α · β · γ Phase (WaveformCanvas) — one screen, 180s.
//
// Each column is an oscilloscope: graticule, a glowing trace with a phosphor
// cursor sweeping across it (brightest just behind the cursor), a soft fill
// and particle-specific sprites riding the wave — heavy slow alpha
// particles, quick little beta electrons, gamma photon flashes. The symbol
// sits in a ring gauge that fills with the phase, and the bar shimmers.
// ==========================================================================

private let abgDuration = 180.0  // SimPhase.abg.duration
private let cursorPeriod = 2.6   // s for the scope cursor to cross

enum ParticleKind {
    case alpha, beta, gamma
}

struct ParticleSpec {
    let kind: ParticleKind
    let rgb: RGB
    let symbol: String
    let name: String
    let subtitle: String
    let unit: String
    let defaultTarget: Double

    var color: Color { rgb.color() }

    static let alpha = ParticleSpec(kind: .alpha, rgb: RGB("0099FF"), symbol: "α", name: "ALPHA RADIATION",
                                    subtitle: "Heavy nucleus particles · 4–9 MeV", unit: "μSv/h", defaultTarget: 1.24)
    static let beta = ParticleSpec(kind: .beta, rgb: RGB("FF4444"), symbol: "β", name: "BETA RADIATION",
                                   subtitle: "Fast electrons/positrons · 0.1–3 MeV", unit: "CPM", defaultTarget: 87.5)
    static let gamma = ParticleSpec(kind: .gamma, rgb: RGB("00C882"), symbol: "γ", name: "GAMMA RADIATION",
                                    subtitle: "High-energy photons · 10 keV–10 MeV", unit: "mR/h", defaultTarget: 0.32)
}

private func waveY(_ kind: ParticleKind, _ frac: Double, _ t: Double, _ height: Double) -> Double {
    let amp = height * 0.32
    switch kind {
    case .gamma:
        // Large bursts separated by silence (particle nature).
        let burst = max(0, sin((frac * 4 - t * 0.7) * Double.pi * 2))
        return -burst * burst * sin(frac * 12 + t) * amp
    case .beta:
        let base = sin(frac * Double.pi * 7 + t * 2.4)
        let noise = sin(frac * Double.pi * 23 + t * 5) * 0.25
        return (base + noise) * amp * 0.8
    case .alpha:
        // Tapers to 0 at both edges.
        let envelope = sin(frac * Double.pi)
        let wave = sin(frac * Double.pi * 18 + t * 6)
        return wave * envelope * amp
    }
}

struct WaveformCanvas: View {
    let spec: ParticleSpec

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                WaveformCanvas.draw(&ctx, w: Double(size.width), h: Double(size.height),
                                    t: simTime(timeline.date), spec: spec)
            }
        }
        // Fade the left/right edges out.
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.06),
                .init(color: .black, location: 0.94),
                .init(color: .clear, location: 1),
            ], startPoint: .leading, endPoint: .trailing)
        }
    }

    static func draw(_ ctx: inout GraphicsContext, w: Double, h: Double, t: Double, spec: ParticleSpec) {
        guard w > 0, h > 0 else { return }
        let c = spec.rgb
        let midY = h / 2
        func at(_ frac: Double) -> Double { midY + waveY(spec.kind, frac, t, h) }

        // --- graticule ---
        var grid = Path()
        var gx = 0.5
        while gx < w {
            grid.move(to: CGPoint(gx, 0))
            grid.addLine(to: CGPoint(gx, h))
            gx += 16
        }
        for i in 1..<6 {
            let y = (h * Double(i) / 6).rounded() + 0.5
            grid.move(to: CGPoint(0, y))
            grid.addLine(to: CGPoint(w, y))
        }
        ctx.stroke(grid, with: .color(Color.white.opacity(0.045)), lineWidth: 1)
        ctx.line(0, midY, w, midY, c.color(0.2), 1)

        // --- trace, and the same line closed to the centre for a soft fill ---
        var trace = Path()
        var fill = Path()
        fill.move(to: CGPoint(0, midY))
        var x = 0.0
        while x <= w {
            let y = at(x / w)
            if x == 0 { trace.move(to: CGPoint(x, y)) } else { trace.addLine(to: CGPoint(x, y)) }
            fill.addLine(to: CGPoint(x, y))
            x += 2
        }
        fill.addLine(to: CGPoint(w, midY))
        fill.closeSubpath()
        ctx.fill(fill, with: .linearGradient(
            Gradient(stops: [
                .init(color: c.color(0.22), location: 0),
                .init(color: c.color(0.02), location: 0.5),
                .init(color: c.color(0.22), location: 1),
            ]),
            startPoint: CGPoint(0, 0), endPoint: CGPoint(0, h)))

        // Phosphor: brightest just behind the cursor, dimmer further back.
        let cur = (t / cursorPeriod).truncatingRemainder(dividingBy: 1)
        var stops: [Gradient.Stop] = []
        for i in 0...12 {
            let fx = Double(i) / 12
            let behind = (cur - fx + 1).truncatingRemainder(dividingBy: 1)
            stops.append(.init(color: c.color(0.35 + 0.65 * pow(1 - behind, 3)), location: fx))
        }
        if cur > 0.002 && cur < 0.998 {
            stops.append(.init(color: c.color(1), location: cur - 0.001))
            stops.append(.init(color: c.color(0.35), location: cur + 0.001))
        }
        stops.sort { $0.location < $1.location }
        let phosphor = GraphicsContext.Shading.linearGradient(
            Gradient(stops: stops), startPoint: CGPoint(0, 0), endPoint: CGPoint(w, 0))

        ctx.blendMode = .plusLighter
        ctx.opacity = 0.16
        ctx.stroke(trace, with: phosphor, style: StrokeStyle(lineWidth: 7, lineJoin: .round))
        ctx.opacity = 0.4
        ctx.stroke(trace, with: phosphor, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
        ctx.opacity = 1
        ctx.stroke(trace, with: phosphor, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))

        // Cursor line with a bright bead where it meets the trace.
        let cx = cur * w
        var cursor = Path()
        cursor.move(to: CGPoint(cx, 0))
        cursor.addLine(to: CGPoint(cx, h))
        ctx.stroke(cursor, with: .linearGradient(
            Gradient(colors: [c.color(0), c.color(0.45), c.color(0)]),
            startPoint: CGPoint(0, 0), endPoint: CGPoint(0, h)), lineWidth: 1)
        ctx.glow(c, cx, at(cur), 10, 0.9)

        // --- particle sprites riding the wave ---
        switch spec.kind {
        case .alpha:
            // Heavy and slow.
            for i in 0..<5 {
                let frac = (Double(i) / 5 + t * 0.06).truncatingRemainder(dividingBy: 1)
                let px = frac * w
                let py = at(frac)
                ctx.glow(c, px, py, 11, 0.85)
                ctx.fill(circle(px, py, 2.4), with: .color(Color.white.opacity(0.9)))
            }
        case .beta:
            // Small and quick, with a short streak behind.
            for i in 0..<9 {
                let frac = (Double(i) / 9 + t * 0.35).truncatingRemainder(dividingBy: 1)
                let tail = max(0, frac - 0.035)
                ctx.line(tail * w, at(tail), frac * w, at(frac),
                         Color(red: 1, green: 220 / 255, blue: 220 / 255, opacity: 0.55), 1.4)
                ctx.glow(c, frac * w, at(frac), 5, 0.9)
            }
        case .gamma:
            // A flash on the tallest peak, plus fast photon sparkles.
            var peakX = 0.0
            var peakDy = 0.0
            var sx = 0.0
            while sx <= w {
                let dy = abs(at(sx / w) - midY)
                if dy > peakDy {
                    peakDy = dy
                    peakX = sx
                }
                sx += 4
            }
            let strength = min(1, peakDy / (h * 0.3))
            if strength > 0.15 { ctx.glow(c, peakX, at(peakX / w), 16, 0.75 * strength) }
            for i in 0..<4 {
                let frac = (Double(i) / 4 + t * 0.5).truncatingRemainder(dividingBy: 1)
                let px = frac * w
                let py = at(frac)
                var spark = Path()
                spark.move(to: CGPoint(px - 3, py))
                spark.addLine(to: CGPoint(px + 3, py))
                spark.move(to: CGPoint(px, py - 3))
                spark.addLine(to: CGPoint(px, py + 3))
                ctx.stroke(spark, with: .color(Color(red: 220 / 255, green: 1, blue: 240 / 255, opacity: 0.8)), lineWidth: 1)
                ctx.glow(c, px, py, 6, 0.8)
            }
        }
    }
}

// Dashed orbit with a particle riding it.
private struct OrbitRing: View {
    let color: Color
    @State private var spinning = false

    var body: some View {
        Circle()
            .stroke(color.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .overlay(alignment: .top) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                    .shadow(color: color, radius: 4)
                    .offset(y: -3)
            }
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) {
                    spinning = true
                }
            }
    }
}

// The white highlight sliding along the progress bar.
private struct BarShimmer: View {
    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let p = (simTime(timeline.date) / 2.2).truncatingRemainder(dividingBy: 1)
                let eased = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
                LinearGradient(colors: [.clear, Color.white.opacity(0.55), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 60)
                    .offset(x: -60 + (geo.size.width + 60) * eased)
            }
        }
    }
}

private struct ABGColumn: View {
    let spec: ParticleSpec
    let target: Double
    let start: Date
    let index: Int

    @State private var appeared = false

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.2)) { context in
            let fraction = clamp(context.date.timeIntervalSince(start) / abgDuration, 0, 1)
            content(fraction)
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .onAppear {
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.7).delay(0.12 * Double(index))) {
                appeared = true
            }
        }
    }

    private func content(_ fraction: Double) -> some View {
        let c = spec.color
        return VStack(spacing: 10) {
            // Symbol in a ring gauge that fills with the phase.
            ZStack {
                Circle()
                    .stroke(spec.rgb.color(0.12), lineWidth: 3)
                    .frame(width: 63, height: 63)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(c, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 63, height: 63)
                    .shadow(color: spec.rgb.color(0.5), radius: 4)
                    .animation(.linear(duration: 0.25), value: fraction)
                OrbitRing(color: c)
                    .frame(width: 86, height: 86)
                Text(spec.symbol)
                    .font(.ras(34, .black))
                    .foregroundStyle(c)
                    .shadow(color: spec.rgb.color(0.5), radius: 9)
            }
            .frame(width: 72, height: 72)
            .padding(.top, 4)
            .padding(.bottom, 2)

            Text(spec.name)
                .font(.ras(12, .bold))
                .tracking(1)
                .foregroundStyle(c)
                .multilineTextAlignment(.center)
            Text(spec.subtitle)
                .font(.ras(9))
                .foregroundStyle(Color.rasTextMuted)
                .multilineTextAlignment(.center)

            WaveformCanvas(spec: spec)
                .frame(height: 96)
                .frame(maxWidth: .infinity)
                .background(Color(hex: "050D18"))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.05), lineWidth: 1))
                .padding(.top, 4)

            Text(String(format: "%.4f", target * fraction))
                .font(.ras(22, .black))
                .monospacedDigit()
                .foregroundStyle(c)
                .shadow(color: spec.rgb.color(0.5), radius: 7)
            Text(spec.unit)
                .font(.ras(9))
                .foregroundStyle(Color.rasTextMuted)
                .padding(.top, -6)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: "2A3A55").opacity(0.35))
                    ZStack(alignment: .leading) {
                        LinearGradient(colors: [spec.rgb.color(0.35), c], startPoint: .leading, endPoint: .trailing)
                        BarShimmer()
                    }
                    .frame(width: geo.size.width * fraction)
                    .clipShape(Capsule())
                    .shadow(color: spec.rgb.color(0.5), radius: 6)
                    .animation(.linear(duration: 0.25), value: fraction)
                }
            }
            .frame(height: 8)
            .padding(.top, 4)
        }
        .padding(.top, 20)
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                Color.rasCard
                LinearGradient(stops: [
                    .init(color: spec.rgb.color(0.12), location: 0),
                    .init(color: spec.rgb.color(0), location: 0.46),
                ], startPoint: .top, endPoint: .bottom)
            }
        )
        // Accent line across the top edge.
        .overlay(alignment: .top) {
            LinearGradient(colors: [.clear, c, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 2)
                .opacity(0.85)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(spec.rgb.color(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 15, y: 10)
    }
}

// Combined Alpha/Beta/Gamma phase. Uses the session's values as the targets
// the readouts count up to, or the reference defaults when a value is 0.
struct ABGPhaseView: View {
    let session: Session?
    let stage: CGSize
    @State private var start = Date()

    private func target(_ spec: ParticleSpec) -> Double {
        guard let session else { return spec.defaultTarget }
        let v: Double
        switch spec.kind {
        case .alpha: v = session.alpha
        case .beta: v = session.beta
        case .gamma: v = session.gamma
        }
        return v > 0 ? v : spec.defaultTarget
    }

    var body: some View {
        // Narrow screens stack the three scopes.
        let layout = stage.width < 660
            ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            ABGColumn(spec: .alpha, target: target(.alpha), start: start, index: 0)
            ABGColumn(spec: .beta, target: target(.beta), start: start, index: 1)
            ABGColumn(spec: .gamma, target: target(.gamma), start: start, index: 2)
        }
        .frame(maxWidth: stage.width < 660 ? 420 : 960)
        .phaseIn()
    }
}

import SwiftUI

// ==========================================================================
// Isotopes Phase.
//
// Each configured isotope gets its own little graph. They come in one at a
// time, 30 seconds each (the same schedule Packages uses): a new graph
// appears, its trace wanders up and down for 30s, then settles on the
// value the admin typed. Settled graphs stay on screen, frozen, so the grid
// fills up as the phase runs.
//
// Layout: 2 across in portrait, 3 across on a landscape iPad. Up to 6
// isotopes -> 30 * 6 + 10s tail.
// ==========================================================================

struct IsotopesPhaseView: View {
    let isotopes: [IsotopeEntry]
    let stage: CGSize
    let onAllRevealed: () -> Void

    @State private var reveal = RevealState()

    private var list: [IsotopeEntry] { Array(isotopes.prefix(6)) }

    private var columns: Int {
        let landscape = stage.width + 64 >= 1024 && stage.width > stage.height
        if landscape { return 3 }
        return stage.width < 500 ? 1 : 2
    }

    var body: some View {
        let count = columns
        let cellMax: CGFloat = count == 3 ? 340 : 360
        VStack(spacing: 10) {
            Text("ISOTOPE ANALYSIS")
                .font(.ras(22, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasGreen)
                // Keeps the heading legible over the glowing network.
                .shadow(color: Color.rasBg.opacity(0.95), radius: 7)
                .shadow(color: Color.rasBg.opacity(0.9), radius: 2)

            if list.isEmpty {
                Text("No isotopes configured.")
                    .foregroundStyle(Color.rasTextMuted)
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(maximum: cellMax), spacing: 18), count: count),
                    spacing: 16
                ) {
                    ForEach(Array(list.prefix(reveal.visible).enumerated()), id: \.element.id) { i, iso in
                        IsotopeGraph(isotope: iso, animating: i == reveal.revealed, locked: i < reveal.revealed,
                                     plotHeight: stage.width < 500 ? 128 : 150)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: 1100)
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            await StaggeredReveal.run(count: list.count, state: $reveal, onAllRevealed: onAllRevealed)
        }
    }
}

// ==========================================================================
// One isotope's graph.
//
//   value    — where the trace comes to rest
//   axisMax  — the top of the Y axis (0 => auto from value)
//
// While loading, the trace wanders slowly over the full height. Over 30
// seconds its centre drifts down onto the value line and the swing
// tightens. Once locked it is frozen exactly where it stopped.
// ==========================================================================

private final class GraphModel {
    var points: [Double] = []
    var start: Double?
    var lastStep = 0.0
}

private let slotSeconds = 30.0
private let stepDt = 0.16 // s between new random-walk points -> slow scroll
private let nPoints = 46

private func easeInOut(_ t: Double) -> Double {
    t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
}

// JS toExponential(1): "1.2e+3"
private func exponential(_ v: Double) -> String {
    var exp = Int(floor(log10(abs(v))))
    var mantissa = (v / pow(10, Double(exp)) * 10).rounded() / 10
    if abs(mantissa) >= 10 {
        mantissa /= 10
        exp += 1
    }
    return "\(String(format: "%.1f", mantissa))e\(exp >= 0 ? "+" : "-")\(abs(exp))"
}

private func formatTick(_ v: Double) -> String {
    let a = abs(v)
    if a == 0 { return "0" }
    if a >= 1000 || a < 0.001 { return exponential(v) }
    if a >= 100 { return String(format: "%.0f", v) }
    if a >= 1 { return String(format: "%.2f", v) }
    return String(format: "%.4f", v)
}

struct IsotopeGraph: View {
    let isotope: IsotopeEntry
    let animating: Bool
    let locked: Bool
    var plotHeight: CGFloat = 150

    @State private var model = GraphModel()

    var body: some View {
        let rgb = RGB(isotope.color)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isotope.label.isEmpty ? "Isotope" : isotope.label)
                    .font(.ras(14, .bold))
                    .foregroundStyle(Color.rasText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(String(format: "%.4f", isotope.value)) \(isotope.unit)")
                    .font(.ras(12, .heavy))
                    .monospacedDigit()
                    .foregroundStyle(rgb.color())
                    .opacity(locked ? 1 : 0.5)
                    .animation(.easeInOut(duration: 0.4), value: locked)
            }

            // Only the still-loading graph needs to tick.
            TimelineView(.animation(minimumInterval: nil, paused: locked)) { timeline in
                Canvas { ctx, size in
                    IsotopeGraph.draw(&ctx, size: size, now: simTime(timeline.date), isotope: isotope,
                                      locked: locked, model: model)
                }
            }
            .frame(height: plotHeight)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.rasCard.opacity(0.74)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rasGreen.opacity(0.19), lineWidth: 1))
        .onAppear {
            // The 30s clock starts the moment this graph lands.
            if model.start == nil {
                model.start = simTime(Date())
                model.lastStep = 0
                model.points = []
            }
        }
    }

    fileprivate static func draw(_ ctx: inout GraphicsContext, size: CGSize, now: Double,
                                 isotope: IsotopeEntry, locked: Bool, model: GraphModel) {
        let w = Double(size.width)
        let h = Double(size.height)
        guard w > 0, h > 0 else { return }
        let color = RGB(isotope.color)

        let stopValue = isotope.value
        let rawMax = isotope.axisMax
        let yMax = rawMax > stopValue && rawMax > 0 ? rawMax : stopValue > 0 ? stopValue * 1.2 : 1

        let padL = 52.0, padR = 12.0, padT = 12.0, padB = 16.0
        let plotW = max(1, w - padL - padR)
        let plotH = max(1, h - padT - padB)
        let x0 = padL
        let yBottom = padT + plotH
        func yFor(_ value: Double) -> Double {
            yBottom - (max(0, min(yMax, value)) / yMax) * plotH
        }

        // --- axes + horizontal gridlines with Y tick labels ---
        var grid = Path()
        let ticks = 4
        for i in 0...ticks {
            let value = yMax * Double(i) / Double(ticks)
            let y = yFor(value)
            grid.move(to: CGPoint(x0, y))
            grid.addLine(to: CGPoint(x0 + plotW, y))
            ctx.text(formatTick(value), x0 - 6, y, size: 10,
                     color: Color(red: 200 / 255, green: 214 / 255, blue: 240 / 255, opacity: 0.7), anchor: .trailing)
        }
        ctx.stroke(grid, with: .color(Color.white.opacity(0.12)), lineWidth: 1)
        var axes = Path()
        axes.move(to: CGPoint(x0, padT))
        axes.addLine(to: CGPoint(x0, yBottom))
        axes.addLine(to: CGPoint(x0 + plotW, yBottom))
        ctx.stroke(axes, with: .color(Color.white.opacity(0.26)), lineWidth: 1)

        // --- time / progress ---
        let elapsed = model.start.map { now - $0 } ?? 0
        // A locked graph is fully settled.
        let p = locked ? 1 : easeInOut(clamp(elapsed / slotSeconds, 0, 1))

        // The centre drifts from mid-axis onto the stop value; the swing
        // tightens but stays alive so the settled line reads as a wiggle.
        let centre = lerp(yMax * 0.55, stopValue, p)
        let settledAmp = stopValue * 0.04 != 0 ? stopValue * 0.04 : yMax * 0.03
        let amp = lerp(yMax * 0.32, max(yMax * 0.045, settledAmp), p)

        if model.points.isEmpty {
            model.points = (0..<nPoints).map { _ in centre + (Double.random(in: 0..<1) - 0.5) * amp }
        }

        // Once its 30s are up it is frozen — only the loading graph walks.
        if !locked {
            while elapsed - model.lastStep >= stepDt {
                model.lastStep += stepDt
                let prev = model.points[model.points.count - 1]
                var next = prev + (Double.random(in: 0..<1) - 0.5) * amp * 0.7 + (centre - prev) * 0.14
                next = max(0, min(yMax, next))
                model.points.append(next)
                if model.points.count > nPoints { model.points.removeFirst() }
            }
        }

        // Fractional offset so the loading trace slides smoothly between
        // steps; a locked graph holds its last frame.
        let frac = locked ? 0 : min(1, (elapsed - model.lastStep) / stepDt)
        let pts = model.points
        func yAt(_ idx: Int) -> Double {
            let i = max(0, min(pts.count - 1, idx))
            let j = max(0, min(pts.count - 1, idx + 1))
            return lerp(pts[i], pts[j], frac)
        }

        let cols = nPoints - 1
        var trace = Path()
        for c in 0...cols {
            let pt = CGPoint(x0 + Double(c) / Double(cols) * plotW, yFor(yAt(c)))
            if c == 0 { trace.move(to: pt) } else { trace.addLine(to: pt) }
        }

        // Soft fill under the line.
        var under = trace
        under.addLine(to: CGPoint(x0 + plotW, yBottom))
        under.addLine(to: CGPoint(x0, yBottom))
        under.closeSubpath()
        ctx.fill(under, with: .color(color.color(0.13)))

        // The stop-value marker the trace settles onto.
        let markY = yFor(stopValue)
        var marker = Path()
        marker.move(to: CGPoint(x0, markY))
        marker.addLine(to: CGPoint(x0 + plotW, markY))
        ctx.stroke(marker, with: .color(color.color(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

        // The trace itself.
        ctx.stroke(trace, with: .color(color.color(1)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }
}

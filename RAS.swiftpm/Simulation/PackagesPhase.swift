import SwiftUI

// ==========================================================================
// Packages Phase.
//
// One package at a time, 30 seconds each, stacking downward as flat boxes.
// Each box's background is the package's colours + pattern, dimmed. While
// the box waits out its 30 seconds, a full-height fill in that same
// colour/pattern sweeps left and right across it. When the time is up the
// name brightens, the value appears, and the sweep eases to rest covering
// units/5 of the box (the "units" chosen in Data Input). The next box then
// lands below it. 10 packages -> 310s, within the engine's 600s budget.
// ==========================================================================

struct PackagesPhaseView: View {
    let packages: [PackageEntry]
    let stage: CGSize
    let onAllRevealed: () -> Void

    @State private var reveal = RevealState()

    // The web build's 56vh and its short-display breakpoint (760px).
    private var windowHeight: CGFloat { stage.height + 110 }
    private var compact: Bool { windowHeight <= 760 }

    var body: some View {
        VStack(spacing: 10) {
            Text("PACKAGE ANALYSIS")
                .font(.ras(22, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasGreen)

            if packages.isEmpty {
                Text("No packages configured.")
                    .foregroundStyle(Color.rasTextMuted)
            } else {
                // Keeps the newest box in view once there are more than fit.
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(Array(packages.prefix(reveal.visible).enumerated()), id: \.element.id) { i, pkg in
                                StackedBook(
                                    pkg: pkg,
                                    title: pkg.name.isEmpty ? "Package \(i + 1)" : pkg.name,
                                    revealed: i < reveal.revealed,
                                    height: compact ? 64 : 76,
                                    valueSize: compact ? 19 : 22
                                )
                                .id(pkg.id)
                                .transition(.opacity)
                            }
                        }
                        .padding(4)
                    }
                    .frame(maxWidth: 720)
                    .frame(maxHeight: windowHeight * 0.56)
                    .fixedSize(horizontal: false, vertical: true)
                    .onChange(of: reveal.visible) {
                        let index = reveal.visible - 1
                        guard packages.indices.contains(index) else { return }
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo(packages[index].id, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            await StaggeredReveal.run(count: packages.count, state: $reveal, onAllRevealed: onAllRevealed)
        }
    }
}

// One box in the stack.
struct StackedBook: View {
    let pkg: PackageEntry
    let title: String
    let revealed: Bool
    var height: CGFloat = 76
    var valueSize: CGFloat = 22

    var body: some View {
        ZStack(alignment: .leading) {
            Color.rasCard

            // The chosen colour/pattern, dimmed, as the whole box background.
            PatternFill(pattern: pkg.pattern, colors: pkg.colors)
                .opacity(0.2)

            PkgSweep(pattern: pkg.pattern, colors: pkg.colors, animating: !revealed, units: pkg.units)

            // White text reads on top of any chosen colour/pattern.
            HStack(spacing: 14) {
                Text(title)
                    .font(.ras(15, .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
                    .opacity(revealed ? 1 : 0.4)
                    .animation(.easeInOut(duration: 0.45), value: revealed)
                Spacer(minLength: 0)
                if revealed {
                    Text(String(format: "%.2f", pkg.value))
                        .font(.ras(valueSize, .black))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 22)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rasGreen.opacity(0.19), lineWidth: 1))
        .animation(.easeIn(duration: 0.3), value: revealed)
    }
}

// ==========================================================================
// The package "loading" sweep. The fill is the package's colour/pattern at
// full strength; its visible width wanders smoothly left <-> right across
// the whole box for 30s. When the package locks in, the width eases to
// units/5 of the box from wherever the wander left it — it glides to its
// stop rather than snapping.
// ==========================================================================

private final class SweepClock {
    var start: Double?
}

struct PkgSweep: View {
    let pattern: String
    let colors: [String]
    let animating: Bool
    let units: Int

    @State private var clock = SweepClock()

    var body: some View {
        GeometryReader { geo in
            // The pattern is drawn once; only the mask width moves per frame.
            PatternFill(pattern: pattern, colors: colors)
                .frame(width: geo.size.width, height: geo.size.height)
                .opacity(0.92)
                .mask(alignment: .leading) {
                    TimelineView(.animation(minimumInterval: nil, paused: !animating)) { timeline in
                        let fraction = widthFraction(simTime(timeline.date))
                        Rectangle()
                            .frame(width: geo.size.width * fraction)
                            .animation(animating ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 1.25),
                                       value: fraction)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                }
        }
        .onAppear {
            if clock.start == nil { clock.start = simTime(Date()) }
        }
    }

    private func widthFraction(_ now: Double) -> Double {
        guard animating else { return Double(min(5, max(1, units))) / 5 }
        let t = now - (clock.start ?? now)
        // Two summed sines -> an irregular, non-repeating wander, 8–96%.
        let wander = 0.5 + 0.5 * sin(t * 1.05 + sin(t * 0.37) * 1.6)
        return (8 + 88 * wander) / 100
    }
}

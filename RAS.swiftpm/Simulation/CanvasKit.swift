import SwiftUI

// ==========================================================================
// Helpers shared by the simulation drawings (globe, radar, burst, scopes,
// isotope graphs, backdrops). Each drawing is a SwiftUI Canvas redrawn by a
// TimelineView, ported line for line from the web build's canvas code.
// ==========================================================================

let TAU = Double.pi * 2
let D2R = Double.pi / 180

// Seconds since launch — an ever-increasing clock like performance.now(), so
// animations never reset or jump when the phase changes.
private let simEpoch = Date()

func simTime(_ date: Date) -> Double {
    date.timeIntervalSince(simEpoch)
}

func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    max(lo, min(hi, v))
}

func easeOut3(_ t: Double) -> Double {
    1 - pow(1 - t, 3)
}

func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

extension CGPoint {
    init(_ x: Double, _ y: Double) {
        self.init(x: CGFloat(x), y: CGFloat(y))
    }
}

func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// An arc drawn by sampling points — avoids any doubt about arc direction
// in a y-down coordinate space. Angles in radians, `from` -> `to`.
func arcPath(_ cx: Double, _ cy: Double, _ r: Double, from: Double, to: Double, steps: Int = 32) -> Path {
    var p = Path()
    for i in 0...steps {
        let a = from + (to - from) * Double(i) / Double(steps)
        let pt = CGPoint(cx + cos(a) * r, cy + sin(a) * r)
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    return p
}

// Hue in 0…1 — mirrors Color(hue:saturation:brightness:).
func hsb(_ hue: Double, _ sat: Double, _ bri: Double, _ alpha: Double) -> Color {
    Color(hue: hue - floor(hue), saturation: sat, brightness: bri, opacity: clamp(alpha, 0, 1))
}

extension GraphicsContext {
    // A soft radial glow — the web build's pre-rendered glow sprite.
    // Pair with blendMode .plusLighter for a bloom that adds up.
    func glow(_ rgb: RGB, _ x: Double, _ y: Double, _ radius: Double, _ alpha: Double = 1) {
        guard alpha > 0, radius > 0 else { return }
        let a = min(1, alpha)
        let gradient = Gradient(stops: [
            .init(color: rgb.color(0.95 * a), location: 0),
            .init(color: rgb.color(0.45 * a), location: 0.18),
            .init(color: rgb.color(0.10 * a), location: 0.5),
            .init(color: rgb.color(0), location: 1),
        ])
        fill(circle(x, y, radius), with: .radialGradient(
            gradient, center: CGPoint(x, y), startRadius: 0, endRadius: CGFloat(radius)))
    }

    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ color: Color, _ width: Double) {
        var p = Path()
        p.move(to: CGPoint(x0, y0))
        p.addLine(to: CGPoint(x1, y1))
        stroke(p, with: .color(color), lineWidth: CGFloat(width))
    }

    func text(_ string: String, _ x: Double, _ y: Double, size: Double, weight: Font.Weight = .regular,
              color: Color, anchor: UnitPoint = .leading) {
        draw(Text(string).font(.system(size: CGFloat(size), weight: weight, design: .monospaced))
                .foregroundColor(color),
             at: CGPoint(x, y), anchor: anchor)
    }
}

// Each phase eases in when it takes over the stage.
struct PhaseIn: ViewModifier {
    var delay: Double = 0
    var offset: CGFloat = 10
    var duration: Double = 0.6
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : offset)
            .scaleEffect(shown ? 1 : 0.985)
            .onAppear {
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: duration).delay(delay)) {
                    shown = true
                }
            }
    }
}

extension View {
    func phaseIn(delay: Double = 0, offset: CGFloat = 10, duration: Double = 0.6) -> some View {
        modifier(PhaseIn(delay: delay, offset: offset, duration: duration))
    }
}

// The glowing phase headings (text-shadow on the web).
extension View {
    func neonGlow(_ color: Color, radius: CGFloat = 9) -> some View {
        shadow(color: color.opacity(0.45), radius: radius)
    }
}

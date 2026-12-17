import SwiftUI

// ==========================================================================
// Radiation Phase — hazard symbol drawn mathematically (RadiationBurstCanvas).
//
// A proper ISO 361 trefoil on a glowing disc that throbs on a heartbeat.
// The only thing leaving the symbol is waves: a ring rolls out every 0.6s —
// a strong one on each heartbeat, a softer one in between — easing out and
// fading as it travels to the edge. No particles.
// ==========================================================================

private let beatPeriod = 1.2           // s between heartbeats
private let emitEvery = beatPeriod / 2 // s between waves
private let waveLife = 3.0             // s for a wave to roll out to the edge

// A sharp beat every 1.2s that decays — drives the throb and the glow.
private func heartbeat(_ t: Double) -> Double {
    exp(-(t.truncatingRemainder(dividingBy: beatPeriod) / beatPeriod) * 6)
}

struct RadiationBurstCanvas: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                RadiationBurstCanvas.draw(&ctx, S: Double(size.width), t: simTime(timeline.date))
            }
        }
    }

    static func draw(_ ctx: inout GraphicsContext, S: Double, t: Double) {
        guard S > 0 else { return }
        let red = RGB.red
        let k = max(0.7, S / 340)
        let cx = S / 2
        let cy = S / 2
        let beat = heartbeat(t)
        let discR = S * 0.17 * (1 + 0.045 * beat)

        // --- ambient red bloom ---
        ctx.blendMode = .normal
        ctx.fill(Path(CGRect(x: 0, y: 0, width: S, height: S)), with: .radialGradient(
            Gradient(colors: [red.color(0.16 + 0.12 * beat), red.color(0)]),
            center: CGPoint(cx, cy), startRadius: 0, endRadius: CGFloat(S * 0.5)))

        // --- waves rolling out from the symbol ---
        ctx.blendMode = .plusLighter
        let maxR = S * 0.49
        let latest = Int(floor(t / emitEvery))
        for n in 0...Int(ceil(waveLife / emitEvery)) {
            let born = Double(latest - n) * emitEvery
            let age = t - born
            if age < 0 || age > waveLife { continue }
            let strong = (latest - n) % 2 == 0 // lands on a heartbeat
            let p = age / waveLife
            let r = discR + (1 - pow(1 - p, 2)) * (maxR - discR)
            let alpha = pow(1 - p, 1.6) * (strong ? 0.75 : 0.4)
            let w = ((strong ? 5 : 3) * (1 - p) + 1) * k
            let hue = 0.02 + 0.06 * (1 - p) // orange near the symbol, red outward
            let ring = circle(cx, cy, r)
            ctx.stroke(ring, with: .color(hsb(hue, 1, 1, alpha * 0.18)), lineWidth: CGFloat(w * 4))
            ctx.stroke(ring, with: .color(hsb(hue, 1, 1, alpha)), lineWidth: CGFloat(w))
        }

        // --- the hazard disc ---
        ctx.glow(red, cx, cy, discR * 2.7, 0.55 + 0.35 * beat)
        ctx.blendMode = .normal
        let disc = circle(cx, cy, discR)
        ctx.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: Color(hex: "FFE27A"), location: 0),
                .init(color: Color(hex: "FFB01F"), location: 0.55),
                .init(color: Color(hex: "FF5A1F"), location: 1),
            ]),
            center: CGPoint(cx - discR * 0.3, cy - discR * 0.35),
            startRadius: CGFloat(discR * 0.1), endRadius: CGFloat(discR * 1.3)))
        ctx.stroke(disc, with: .color(Color(red: 60 / 255, green: 10 / 255, blue: 0, opacity: 0.6)),
                   lineWidth: CGFloat(2 * k))
        ctx.stroke(circle(cx, cy, discR + 4 * k), with: .color(RGB.orange.color(0.85)), lineWidth: CGFloat(1.5 * k))

        // ISO 361 proportions: centre radius rc, blades from 1.5rc to 5rc,
        // each 60° wide, 120° apart. Turns slowly.
        let rc = discR * 0.18
        let spin = t * 20 * D2R
        var trefoil = Path()
        for i in 0..<3 {
            let a = spin + Double(i) * (TAU / 3) - Double.pi / 2
            let steps = 16
            for s in 0...steps {
                let ang = (a - Double.pi / 6) + (Double.pi / 3) * Double(s) / Double(steps)
                let pt = CGPoint(cx + cos(ang) * rc * 5, cy + sin(ang) * rc * 5)
                if s == 0 { trefoil.move(to: pt) } else { trefoil.addLine(to: pt) }
            }
            for s in 0...steps {
                let ang = (a + Double.pi / 6) - (Double.pi / 3) * Double(s) / Double(steps)
                trefoil.addLine(to: CGPoint(cx + cos(ang) * rc * 1.5, cy + sin(ang) * rc * 1.5))
            }
            trefoil.closeSubpath()
        }
        trefoil.addPath(circle(cx, cy, rc))
        ctx.fill(trefoil, with: .color(Color(hex: "1A0700")))

        // Glossy highlight on top.
        ctx.fill(disc, with: .radialGradient(
            Gradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0)]),
            center: CGPoint(cx - discR * 0.4, cy - discR * 0.5), startRadius: 0, endRadius: CGFloat(discR * 0.9)))
    }
}

// Radiation Phase — hazard burst + the blinking "PRIMARY RADIATION
// DETECTED" banner. No bar graph.
struct RadiationPhaseView: View {
    let stage: CGSize
    @State private var dim = false

    var body: some View {
        let size = max(200, min(340, stage.width, stage.height - 70))
        VStack(spacing: 20) {
            Text("⚠ PRIMARY RADIATION DETECTED")
                .font(.ras(20, .black))
                .tracking(2)
                .foregroundStyle(Color.rasRed)
                .shadow(color: Color.rasRed.opacity(0.65), radius: 8)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(HazardStripes().clipShape(RoundedRectangle(cornerRadius: 8)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasRed.opacity(0.4), lineWidth: 1))
                .shadow(color: Color.rasRed.opacity(0.18), radius: 12)
                .opacity(dim ? 0.4 : 1)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) {
                        dim = true
                    }
                }

            RadiationBurstCanvas()
                .frame(width: size, height: size)
        }
        .phaseIn()
    }
}

// Faint diagonal hazard stripes behind the banner.
private struct HazardStripes: View {
    var body: some View {
        Canvas { ctx, size in
            let w = Double(size.width)
            let h = Double(size.height)
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(RGB.red.color(0.03)))
            var stripes = Path()
            let band = 10 * 2.0.squareRoot()
            var x = -h
            while x < w + h {
                stripes.move(to: CGPoint(x, h))
                stripes.addLine(to: CGPoint(x + band, h))
                stripes.addLine(to: CGPoint(x + band + h, 0))
                stripes.addLine(to: CGPoint(x + h, 0))
                stripes.closeSubpath()
                x += band * 2
            }
            ctx.fill(stripes, with: .color(RGB.red.color(0.12)))
        }
    }
}

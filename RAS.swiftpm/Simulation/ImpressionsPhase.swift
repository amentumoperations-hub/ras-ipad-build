import SwiftUI

// ==========================================================================
// Impressions Phase — the LAST phase. The sequence stops here: no complete
// screen, no report.
//
// The card rises in, the text is revealed top to bottom, then the
// "complete" chip arrives with its tick drawing itself.
// ==========================================================================

struct ImpressionsPhaseView: View {
    let impressions: String

    @State private var cardIn = false
    @State private var textIn = false
    @State private var chipIn = false
    @State private var ringDrawn = false
    @State private var tickDrawn = false
    @State private var chipGlow = false

    private var text: String {
        let trimmed = impressions.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No impressions recorded." : trimmed
    }

    private static let rise = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.8)

    var body: some View {
        VStack(spacing: 6) {
            Text("FINAL IMPRESSIONS")
                .font(.ras(24, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasGreen)
                .neonGlow(.rasGreen)
            Text("Analysis Summary Report")
                .font(.ras(13))
                .foregroundStyle(Color.rasTextMuted)
                .padding(.bottom, 16)

            ScrollView {
                Text(text)
                    .font(.ras(15))
                    .foregroundStyle(Color.rasText)
                    .lineSpacing(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(30)
                    .mask { revealMask }
            }
            .frame(maxWidth: 780)
            .frame(maxHeight: 340)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                ZStack(alignment: .top) {
                    Color.rasCard
                    LinearGradient(colors: [Color.rasGreen.opacity(0.08), Color.rasGreen.opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 140)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.rasGreen.opacity(0.55), lineWidth: 1))
            .shadow(color: Color.rasGreen.opacity(0.1), radius: 20)
            .shadow(color: .black.opacity(0.35), radius: 20, y: 18)
            .opacity(cardIn ? 1 : 0)
            .offset(y: cardIn ? 0 : 18)
            .scaleEffect(cardIn ? 1 : 0.98)

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: ringDrawn ? 1 : 0)
                        .stroke(Color.rasGreen.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1.5)
                    CheckMark()
                        .trim(from: 0, to: tickDrawn ? 1 : 0)
                        .stroke(Color.rasGreen, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .frame(width: 18, height: 18)
                Text("All phases complete")
                    .font(.ras(12, .semibold))
                    .foregroundStyle(Color.rasGreen)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Color.rasGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rasGreen.opacity(0.3), lineWidth: 1))
            .shadow(color: Color.rasGreen.opacity(chipGlow ? 0.3 : 0), radius: 11)
            .padding(.top, 16)
            .opacity(chipIn ? 1 : 0)
            .offset(y: chipIn ? 0 : 18)
            .scaleEffect(chipIn ? 1 : 0.98)
        }
        .frame(maxWidth: .infinity)
        .phaseIn()
        .onAppear(perform: play)
    }

    // A soft-edged mask that slides up, revealing the text top to bottom.
    private var revealMask: some View {
        GeometryReader { geo in
            LinearGradient(stops: [
                .init(color: .black, location: 0.46),
                .init(color: .clear, location: 0.54),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: geo.size.width, height: geo.size.height * 2.2)
            .offset(y: textIn ? 0 : -geo.size.height * 1.2)
        }
    }

    private func play() {
        withAnimation(Self.rise.delay(0.1)) { cardIn = true }
        withAnimation(.easeOut(duration: 1.8).delay(0.5)) { textIn = true }
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.6).delay(1.9)) { chipIn = true }
        withAnimation(.easeOut(duration: 0.6).delay(2.1)) { ringDrawn = true }
        withAnimation(.easeOut(duration: 0.4).delay(2.5)) { tickDrawn = true }
        withAnimation(.easeInOut(duration: 2.4).delay(2.6).repeatForever(autoreverses: true)) { chipGlow = true }
    }
}

// The tick from the web build's 24×24 SVG: M7 12.5 l3.2 3.2 L17 9
private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 7 * s, y: rect.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: rect.minX + 10.2 * s, y: rect.minY + 15.7 * s))
        p.addLine(to: CGPoint(x: rect.minX + 17 * s, y: rect.minY + 9 * s))
        return p
    }
}

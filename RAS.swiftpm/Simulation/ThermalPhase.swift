import SwiftUI
import UIKit

// ==========================================================================
// Thermal Phase — shows the uploaded heat-signature photo.
// No hotspot ring (there is no marking step), and no colour filter: the
// upload is already a thermal image, so it is shown exactly as-is.
// ==========================================================================

struct ThermalPhaseView: View {
    let imageDataURL: String?
    let stage: CGSize

    @State private var image: UIImage?

    var body: some View {
        let width = max(240, min(820, stage.width))
        let height = max(160, min(420, width * 420 / 820, stage.height - 120))
        VStack(spacing: 20) {
            Text("🌡 THERMAL IMAGING")
                .font(.ras(22, .bold))
                .tracking(2)
                .foregroundStyle(Color.rasOrange)

            ZStack {
                Color.rasCard
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Text("No thermal image loaded")
                        .font(.ras(16))
                        .foregroundStyle(Color.rasTextMuted)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rasOrange.opacity(0.25), lineWidth: 1))

            Text("🌡 Thermal analysis active")
                .font(.ras(12, .semibold))
                .foregroundStyle(Color.rasOrange)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Color.rasOrange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
        .phaseIn()
        .onAppear {
            image = ImageEncoding.image(fromDataURL: imageDataURL)
        }
    }
}

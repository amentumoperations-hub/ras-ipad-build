import SwiftUI
import UIKit

// ==========================================================================
// Simulation screen. Titlebar is just title + phase pill + End — no timer,
// no footer bar, no phase dots. The sequence stops after Impressions — no
// "complete" screen, no report generation.
//
// iPad-specific: auto-lock is held off while the sequence runs (it lasts up
// to ~20 minutes), and restored when you leave.
// ==========================================================================

@MainActor
struct SimulationView: View {
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var appState: AppState

    @StateObject private var engine = SimulationEngine()
    @State private var showEndConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            ZStack {
                // Isotopes has its node network; every other phase the waves.
                if engine.phase.key == .isotopes {
                    NetworkBackdrop()
                } else {
                    WaveBackdrop()
                }

                GeometryReader { geo in
                    let stage = CGSize(width: max(0, geo.size.width - 64), height: max(0, geo.size.height - 64))
                    ScrollView {
                        phaseView(stage)
                            .id(engine.phaseIndex)
                            .padding(32)
                            .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .background(Color.rasBg.ignoresSafeArea())
        .overlay { RASAlertOverlay(content: endAlert) }
        .onAppear {
            engine.start()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            engine.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var titleBar: some View {
        HStack(spacing: 10) {
            Text("☢  RADIATION ANALYSIS")
                .font(.ras(12, .semibold))
                .tracking(1)
                .foregroundStyle(Color.rasTextSec)
            Spacer()
            Text(engine.phase.title)
                .font(.ras(10, .bold))
                .tracking(1)
                .foregroundStyle(Color.rasGreen)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(Color.rasCard, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rasBorder, lineWidth: 1))
                .animation(nil, value: engine.phaseIndex)
            Button {
                showEndConfirm = true
            } label: {
                Text("✕ End")
                    .font(.ras(12, .medium))
                    .foregroundStyle(Color.rasRed)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.rasBtnBg, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(RASScalePressStyle())
        }
        .padding(.horizontal, 20)
        .frame(height: 46)
        .background(Color.rasSidebar.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    private var endAlert: AlertContent? {
        guard showEndConfirm else { return nil }
        return AlertContent(
            title: "End analysis?",
            message: "This will stop the sequence and return to the main menu.",
            actions: [
                AlertAction(label: "Cancel", role: .cancel) { showEndConfirm = false },
                AlertAction(label: "End", role: .destructive) {
                    showEndConfirm = false
                    engine.stop()
                    router.go(.mainMenu)
                },
            ]
        )
    }

    @ViewBuilder
    private func phaseView(_ stage: CGSize) -> some View {
        let session = appState.activeSession
        switch engine.phase.key {
        case .connect:
            ConnectPhaseView(stage: stage)
        case .detect:
            DetectPhaseView(stage: stage)
        case .thermal:
            ThermalPhaseView(imageDataURL: session?.thermalImageBase64, stage: stage)
        case .radiation:
            RadiationPhaseView(stage: stage)
        case .abg:
            ABGPhaseView(session: session, stage: stage)
        case .isotopes:
            IsotopesPhaseView(isotopes: session?.isotopes ?? [], stage: stage) {
                if engine.phase.key == .isotopes { engine.advance() }
            }
        case .packages:
            PackagesPhaseView(packages: session?.packages ?? [], stage: stage) {
                if engine.phase.key == .packages { engine.advance() }
            }
        case .impressions:
            ImpressionsPhaseView(impressions: session?.impressions ?? "")
        }
    }
}

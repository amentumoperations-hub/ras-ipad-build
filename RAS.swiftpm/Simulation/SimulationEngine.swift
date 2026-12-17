import Foundation

// ==========================================================================
// Simulation phase engine. Timings copied exactly from the reference
// PHASES table. Thermal sits right after Detect. There is no "complete"
// phase — the engine simply stops advancing once Impressions' time is up.
//
// Isotopes and Packages also advance themselves early, as soon as their
// one-every-30-seconds reveal has finished (see StaggeredReveal).
// ==========================================================================

enum PhaseKey: String {
    case connect, detect, thermal, radiation, abg, isotopes, packages, impressions
}

struct SimPhase {
    let key: PhaseKey
    let title: String
    let duration: Double
}

let simPhases: [SimPhase] = [
    SimPhase(key: .connect, title: "ESTABLISHING CONNECTION", duration: 60),
    SimPhase(key: .detect, title: "SCANNING FOR RADIATION SOURCE", duration: 60),
    SimPhase(key: .thermal, title: "THERMAL IMAGING", duration: 20),
    SimPhase(key: .radiation, title: "PRIMARY RADIATION DETECTED", duration: 30),
    SimPhase(key: .abg, title: "α · β · γ ANALYSIS", duration: 180),
    SimPhase(key: .isotopes, title: "ISOTOPE ANALYSIS", duration: 190),
    SimPhase(key: .packages, title: "PACKAGE ANALYSIS", duration: 600),
    SimPhase(key: .impressions, title: "FINAL IMPRESSIONS", duration: 20),
]

@MainActor
final class SimulationEngine: ObservableObject {
    @Published private(set) var phaseIndex = 0
    @Published private(set) var phaseStartDate = Date()

    private var timer: Task<Void, Never>?
    private var holdTimer: Task<Void, Never>?

    var phase: SimPhase { simPhases[phaseIndex] }

    func start() {
        goTo(0)
    }

    func stop() {
        clearTimers()
    }

    private func clearTimers() {
        timer?.cancel()
        holdTimer?.cancel()
        timer = nil
        holdTimer = nil
    }

    private func goTo(_ index: Int) {
        clearTimers()
        phaseIndex = index
        phaseStartDate = Date()
        let duration = simPhases[index].duration
        timer = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.advance()
        }
    }

    func advance() {
        let idx = phaseIndex
        guard idx + 1 < simPhases.count else {
            // Impressions was the last phase — just stop here.
            clearTimers()
            return
        }
        let next = idx + 1
        if simPhases[idx].key == .packages && simPhases[next].key == .impressions {
            // Hold for 10s after the last package finishes before moving on
            // to Impressions (the reference's asyncAfter + 10).
            guard holdTimer == nil else { return }
            timer?.cancel()
            timer = nil
            holdTimer = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { return }
                self?.goTo(next)
            }
        } else {
            goTo(next)
        }
    }
}

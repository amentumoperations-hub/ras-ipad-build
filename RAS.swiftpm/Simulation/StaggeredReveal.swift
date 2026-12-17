import SwiftUI

// ==========================================================================
// The reveal schedule shared by the Isotopes and Packages phases.
//
// One item at a time, 30 seconds each:
//
//   t=0s    item 1 lands, still loading
//   t=30s   item 1 locks in  AND  item 2 lands
//   t=60s   item 2 locks in  AND  item 3 lands
//   ...
//   t=n*30s last item locks in, then a 10s hold before the phase advances
//
// So 3 packages take 100s, 10 take 310s, 6 isotopes take 190s.
// ==========================================================================

struct RevealState: Equatable {
    var visible = 0
    var revealed = 0
}

enum StaggeredReveal {
    static let slot: Double = 30
    static let tail: Double = 10

    @MainActor
    static func run(count: Int, state: Binding<RevealState>, onAllRevealed: @escaping () -> Void) async {
        state.wrappedValue = RevealState(visible: count > 0 ? 1 : 0, revealed: 0)
        for i in 0..<count {
            guard await sleep(slot) else { return }
            var next = state.wrappedValue
            next.revealed = i + 1
            if i + 1 < count { next.visible = i + 2 }
            withAnimation(.easeIn(duration: 0.4)) {
                state.wrappedValue = next
            }
        }
        guard await sleep(tail) else { return }
        onAllRevealed()
    }

    // false when the phase went away mid-wait.
    private static func sleep(_ seconds: Double) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        return !Task.isCancelled
    }
}

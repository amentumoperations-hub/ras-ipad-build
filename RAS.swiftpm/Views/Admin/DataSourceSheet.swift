import SwiftUI

// ==========================================================================
// Where this iPad keeps its data. iPad-only — the web build always talks to
// the server it was loaded from.
//
//   * On this iPad  — sessions and accounts are stored on the device.
//   * Server        — the address of the deployed RAS backend (the same one
//                     the web app uses), so both share one dataset.
//
// Switching signs both halves out, because the accounts are different.
// ==========================================================================

@MainActor
struct DataSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var adminState: AdminState

    @State private var address = DataSource.serverURL
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.ras(15))
                    .foregroundStyle(Color.rasTextSec)
                Spacer()
                Text("DATA SOURCE")
                    .font(.ras(10, .bold))
                    .tracking(2)
                    .foregroundStyle(Color.rasTextSec)
                Spacer()
                Button("Save") { save(address) }
                    .font(.ras(15, .bold))
                    .foregroundStyle(Color.rasOrange)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.rasBorder).frame(height: 1) }

            VStack(alignment: .leading, spacing: 14) {
                Text("SERVER ADDRESS")
                    .font(.ras(11, .bold))
                    .tracking(1)
                    .foregroundStyle(Color.rasTextSec)

                RASTextField(placeholder: "https://your-domain.com  (leave empty for this iPad)",
                             text: $address, keyboard: .URL, onSubmit: { save(address) })

                Text("Enter the address of the RAS server to share sessions and accounts with the web app. Leave it empty to keep everything on this iPad (starter accounts: admin / radiation and operator / operator).")
                    .font(.ras(12))
                    .foregroundStyle(Color.rasTextMuted)
                    .lineSpacing(3)

                if let error {
                    Text(error)
                        .font(.ras(12))
                        .foregroundStyle(Color.rasRed)
                }

                HStack(spacing: 10) {
                    Button("Use this iPad") { save("") }
                        .buttonStyle(RASOutlineButtonStyle())
                    Spacer()
                    Text("Current: \(DataSource.label)")
                        .font(.ras(11))
                        .foregroundStyle(Color.rasTextMuted)
                        .lineLimit(1)
                }
            }
            .padding(20)

            Spacer(minLength: 0)
        }
        .background(Color.rasSurface.ignoresSafeArea())
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }

    private func save(_ raw: String) {
        guard let clean = DataSource.normalize(raw) else {
            error = "That does not look like a server address."
            return
        }
        if clean != DataSource.serverURL {
            DataSource.serverURL = clean
            appState.logout()
            adminState.logout()
            router.go(.adminLogin)
        }
        dismiss()
    }
}

import SwiftUI

// ==========================================================================
// Shared Sidebar (AppSidebar).
//
// The nav items are passed in rather than hardcoded, because the two halves
// of the app have different ones: the app half shows only "Main" (Settings
// is deliberately not reachable from there), while the control panel shows
// its own screens. The control-panel variant is orange instead of green so
// it is obvious which door you came through.
// ==========================================================================

struct SidebarItem: Identifiable {
    let id: String
    let label: String
    let icon: String
    let action: () -> Void
}

struct Sidebar: View {
    enum Variant { case app, admin }

    var variant: Variant = .app
    var active: String
    var items: [SidebarItem]
    var onSignOut: (() -> Void)?
    var footer: String

    private var accent: Color { variant == .admin ? .rasOrange : .rasGreen }

    var body: some View {
        VStack(spacing: 10) {
            logo
                .padding(.top, 28)

            Text(variant == .admin ? "CONTROL" : "R.A.S")
                .font(.ras(13, .black))
                .tracking(variant == .admin ? 3 : 5)
                .foregroundStyle(accent)
                .padding(.bottom, 26)

            VStack(spacing: 0) {
                ForEach(items) { item in
                    Button(action: item.action) {
                        HStack(spacing: 12) {
                            Text(item.icon)
                                .font(.ras(17))
                                .frame(width: 24)
                            Text(item.label)
                                .font(.ras(13))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(active == item.id ? accent : Color.rasText)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(
                            active == item.id ? Color.rasHover : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10)
                }
            }

            Spacer(minLength: 0)

            if let onSignOut {
                VStack(spacing: 6) {
                    Button(action: onSignOut) {
                        Text("Sign out")
                            .font(.ras(11, .semibold))
                            .foregroundStyle(Color.rasTextSec)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.rasBorder).frame(height: 1)
                }
                .padding(.horizontal, 10)
            }

            Text(footer)
                .font(.ras(10))
                .foregroundStyle(Color.rasTextMuted)
                .multilineTextAlignment(.center)
                .padding(.bottom, 20)
        }
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .background(Color.rasSidebar.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.rasBorder).frame(width: 1).ignoresSafeArea()
        }
    }

    private var logo: some View {
        let colors: [Color] = variant == .admin
            ? [.rasOrange, Color(hex: "CC3300")]
            : [.rasGreen, Color(hex: "0055CC")]
        return Text(variant == .admin ? "⚙" : "☢")
            .font(.ras(26))
            .foregroundStyle(variant == .admin ? Color.rasAdminInk : Color.white)
            .frame(width: 56, height: 56)
            .background(
                Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .shadow(color: (variant == .admin ? Color.rasOrange : Color.rasGreen).opacity(0.3), radius: 8)
    }
}

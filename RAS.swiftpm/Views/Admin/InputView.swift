import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// ==========================================================================
// Data Input — lives inside the control panel, reached from Settings.
//
//   * RADIATION VALUES  α / β / γ
//   * PACKAGES (max 10) — name, value, colours + pattern, units 1–5
//   * ISOTOPES (max 6)  — name, stop value, Y-axis max, unit, graph colour
//   * HEAT SIGNATURE PHOTO — uploaded as-is, no tap-to-mark step
//   * IMPRESSIONS — typed, or extracted from a PDF
//
// Autosaves ~800ms after you stop typing, so "Cancel" does not discard what
// you typed — it just returns to Settings. "Save" saves and returns; "Save &
// Load Device" also makes this the session every operator runs.
// ==========================================================================

private struct InputSnapshot: Equatable {
    var alpha: String
    var beta: String
    var gamma: String
    var packages: [PackageDraft]
    var isotopes: [IsotopeDraft]
    var impressions: String
    var thermal: String?
}

@MainActor
struct InputView: View {
    private enum ImportKind { case image, pdf }

    @EnvironmentObject private var router: Router
    @EnvironmentObject private var admin: AdminState

    @State private var alphaText = ""
    @State private var betaText = ""
    @State private var gammaText = ""
    @State private var packages: [PackageDraft] = []
    @State private var isotopes: [IsotopeDraft] = []
    @State private var impressions = ""
    @State private var thermal: String?
    @State private var thermalPreview: UIImage?

    // The id/createdAt this visit saves under — reused by every autosave and
    // the final save, so they all update the same session.
    @State private var shellId = ""
    @State private var shellCreatedAt = ""
    @State private var didLoad = false

    @State private var editingPackageId: String?
    @State private var editingIsotopeId: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var importKind: ImportKind = .image
    @State private var showImporter = false
    @State private var autosaveTask: Task<Void, Never>?
    @StateObject private var toast = ToastController(duration: 2.5)

    private var snapshot: InputSnapshot {
        InputSnapshot(alpha: alphaText, beta: betaText, gamma: gammaText, packages: packages,
                      isotopes: isotopes, impressions: impressions, thermal: thermal)
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    radiationSection
                    packagesSection
                    isotopesSection
                    thermalSection
                    impressionsSection
                }
                .padding(24)
                .frame(maxWidth: 900, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            actionBar
        }
        .background(Color.rasBg)
        .overlay { ToastView(message: toast.message, bottomOffset: 90) }
        .overlay { pickerOverlay }
        .onAppear(perform: prefill)
        .onDisappear { autosaveTask?.cancel() }
        .onChange(of: snapshot) { scheduleAutosave() }
        .onChange(of: thermal) { thermalPreview = ImageEncoding.image(fromDataURL: thermal) }
        .onChange(of: photoItem) { loadPhoto() }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: importKind == .pdf ? [.pdf] : [.image]) { result in
            handleImport(result)
        }
    }

    // ---- chrome --------------------------------------------------------------------

    private var titleBar: some View {
        HStack(spacing: 12) {
            Button {
                router.go(.settings)
            } label: {
                Text("← Settings")
                    .font(.ras(13))
                    .foregroundStyle(Color.rasTextSec)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.rasBtnBg, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rasBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text("Data Input")
                .font(.ras(14, .semibold))
                .foregroundStyle(Color.rasText)
            Spacer()
        }
        .padding(.horizontal, 20)
        .frame(height: 50)
        .background(Color.rasSidebar.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Spacer()
            Button("Cancel") { router.go(.settings) }
                .buttonStyle(RASOutlineButtonStyle())
            Button("Save") { saveData(load: false) }
                .buttonStyle(RASOutlineButtonStyle())
            Button("💾  SAVE & LOAD DEVICE") { saveData(load: true) }
                .buttonStyle(RASAccentButtonStyle(height: 44))
                .frame(width: 200)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color.rasSidebar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.rasBorder).frame(height: 1) }
    }

    // ---- sections ------------------------------------------------------------------

    private var radiationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("RADIATION VALUES")
            HStack(spacing: 16) {
                RadField(label: "α  ALPHA", color: .rasAlpha, text: $alphaText)
                RadField(label: "β  BETA", color: .rasBeta, text: $betaText)
                RadField(label: "γ  GAMMA", color: .rasGamma, text: $gammaText)
            }
            .rasCard()
        }
    }

    private var packagesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionRow("PACKAGES", hint: "(max 10)") {
                Button("+ Add Package") {
                    if packages.count < 10 { packages.append(PackageDraft()) }
                }
                .buttonStyle(RASOutlineButtonStyle())
                .disabled(packages.count >= 10)
            }
            VStack(spacing: 6) {
                ForEach($packages) { $pkg in
                    PackageRowView(
                        pkg: $pkg,
                        onSwatch: { editingPackageId = pkg.id },
                        onDelete: { packages.removeAll { $0.id == pkg.id } }
                    )
                }
            }
        }
    }

    private var isotopesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionRow("ISOTOPES", hint: "(max 6)") {
                Button("+ Add Isotope") {
                    if isotopes.count < 6 { isotopes.append(IsotopeDraft()) }
                }
                .buttonStyle(RASOutlineButtonStyle())
                .disabled(isotopes.count >= 6)
            }
            VStack(spacing: 6) {
                ForEach($isotopes) { $iso in
                    IsotopeRowView(
                        iso: $iso,
                        onSwatch: { editingIsotopeId = iso.id },
                        onDelete: { isotopes.removeAll { $0.id == iso.id } }
                    )
                }
            }
        }
    }

    private var thermalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("HEAT SIGNATURE PHOTO")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text("🖼 Photo Library")
                    }
                    .buttonStyle(RASOutlineButtonStyle())
                    Button("📁 Browse Files") {
                        importKind = .image
                        showImporter = true
                    }
                    .buttonStyle(RASOutlineButtonStyle())
                    if thermal != nil {
                        Button("Remove") { thermal = nil }
                            .buttonStyle(RASMiniButtonStyle(danger: true))
                    }
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color(hex: "050D18"))
                    if let thermalPreview {
                        // The input preview keeps the web build's thermal look.
                        Image(uiImage: thermalPreview)
                            .resizable()
                            .scaledToFit()
                            .hueRotation(.degrees(185))
                            .saturation(2.8)
                            .contrast(1.15)
                            .brightness(0.06)
                    } else {
                        VStack(spacing: 8) {
                            Text("🌡").font(.ras(36))
                            Text("Upload the heat signature photo of the object")
                                .font(.ras(13))
                                .foregroundStyle(Color.rasTextMuted)
                                .multilineTextAlignment(.center)
                            Text("Supports JPG, PNG, HEIC")
                                .font(.ras(10))
                                .foregroundStyle(Color.rasBorder)
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rasOrange.opacity(0.25), lineWidth: 2))
            }
            .rasCard()
        }
    }

    private var impressionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionRow("IMPRESSIONS", hint: nil) {
                Button("📄 Extract from PDF") {
                    importKind = .pdf
                    showImporter = true
                }
                .buttonStyle(RASOutlineButtonStyle())
            }
            TextEditor(text: $impressions)
                .font(.ras(13))
                .foregroundStyle(Color.rasText)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 140)
                .background(Color.rasInputBg, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rasBorder, lineWidth: 1))
        }
    }

    private func sectionRow<Trailing: View>(_ title: String, hint: String?,
                                            @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 8) {
            SectionHeader(title)
            if let hint {
                Text(hint)
                    .font(.ras(10))
                    .foregroundStyle(Color.rasTextMuted)
            }
            Spacer()
            trailing()
        }
    }

    // ---- colour picker -------------------------------------------------------------

    @ViewBuilder
    private var pickerOverlay: some View {
        if let id = editingPackageId, let pkg = packages.first(where: { $0.id == id }) {
            ColorPickerSheet(
                initialColors: pkg.colors,
                initialPattern: pkg.pattern,
                singleColor: false,
                onSelect: { colors, pattern in
                    if let idx = packages.firstIndex(where: { $0.id == id }) {
                        packages[idx].colors = colors
                        packages[idx].pattern = pattern
                    }
                    editingPackageId = nil
                },
                onCancel: { editingPackageId = nil }
            )
        } else if let id = editingIsotopeId, let iso = isotopes.first(where: { $0.id == id }) {
            ColorPickerSheet(
                initialColors: [iso.color],
                initialPattern: "solid",
                singleColor: true,
                onSelect: { colors, _ in
                    if let idx = isotopes.firstIndex(where: { $0.id == id }) {
                        isotopes[idx].color = Hex.clean(colors.first)
                    }
                    editingIsotopeId = nil
                },
                onCancel: { editingIsotopeId = nil }
            )
        }
    }

    // ---- data ----------------------------------------------------------------------

    // Pre-fills from whichever session Settings sent us to edit; no target
    // means a brand-new session.
    private func prefill() {
        guard !didLoad else { return }
        didLoad = true
        if let s = admin.editTarget {
            shellId = s.id
            shellCreatedAt = s.createdAt
            alphaText = s.alpha == 0 ? "" : jsNumber(s.alpha)
            betaText = s.beta == 0 ? "" : jsNumber(s.beta)
            gammaText = s.gamma == 0 ? "" : jsNumber(s.gamma)
            packages = s.packages.map { PackageDraft($0) }
            isotopes = s.isotopes.map { IsotopeDraft($0) }
            impressions = s.impressions
            thermal = s.thermalImageBase64
            thermalPreview = ImageEncoding.image(fromDataURL: s.thermalImageBase64)
        } else {
            let fresh = Session()
            shellId = fresh.id
            shellCreatedAt = fresh.createdAt
        }
    }

    private func buildSession() -> Session {
        Session(
            id: shellId,
            createdAt: shellCreatedAt,
            alpha: parseNumber(alphaText),
            beta: parseNumber(betaText),
            gamma: parseNumber(gammaText),
            packages: packages.map(\.entry),
            isotopes: isotopes.map(\.entry),
            impressions: impressions.trimmingCharacters(in: .whitespacesAndNewlines),
            thermalImageBase64: thermal
        )
    }

    // Debounced so fast typing does not fire a save per keystroke.
    private func scheduleAutosave() {
        guard didLoad, !shellId.isEmpty else { return }
        autosaveTask?.cancel()
        let session = buildSession()
        autosaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            // Best effort — the next change tries again, and Save surfaces a
            // real error if the backend is genuinely unreachable.
            _ = try? await admin.saveSession(session)
        }
    }

    // `load` also makes this the device every operator runs.
    private func saveData(load: Bool) {
        autosaveTask?.cancel()
        let session = buildSession()
        Task { @MainActor in
            do {
                try await admin.saveSession(session)
                if load { try await admin.setActiveSession(session.id) }
                toast.show(load ? "\(session.label) saved & loaded!" : "\(session.label) saved!")
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                router.go(.settings)
            } catch {
                toast.show(error.localizedDescription)
            }
        }
    }

    private func loadPhoto() {
        guard let item = photoItem else { return }
        Task { @MainActor in
            defer { photoItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let url = ImageEncoding.dataURL(from: data) else {
                toast.show("Couldn't read that photo")
                return
            }
            thermal = url
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        switch importKind {
        case .image:
            guard let data = ImageEncoding.readPicked(url), let dataURL = ImageEncoding.dataURL(from: data) else {
                toast.show("Couldn't read that image")
                return
            }
            thermal = dataURL
        case .pdf:
            guard let text = PDFText.extract(url) else {
                toast.show("Couldn't read that PDF")
                return
            }
            let existing = impressions.trimmingCharacters(in: .whitespacesAndNewlines)
            impressions = existing.isEmpty ? text : "\(existing)\n\n--- Extracted from PDF ---\n\(text)"
        }
    }
}

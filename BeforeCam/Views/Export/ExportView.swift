import StoreKit
import SwiftUI
import UIKit

/// The export sheet: one tap builds either the full claim packet (PDF report, untouched originals and
/// manifest.json in one ZIP) or the PDF report alone, then hands it to Files, Google Drive or the share sheet.
/// Nothing is uploaded by the app itself; there is no account and no sign-in.
struct ExportView: View {
    let stay: Stay

    @EnvironmentObject private var store: SubscriptionStore
    @AppStorage("burnInTime") private var burnInTime = true
    @State private var showingPaywall = false
    @AppStorage("inspectorName") private var savedInspectorName = ""
    @State private var options = ExportOptions()
    @State private var building = false
    @State private var output: ReportBuilder.Output?
    @State private var errorMessage: String?
    @State private var buildingContents: ExportOptions.Contents?
    @State private var sharing: ExportHandOff?
    @State private var saving: ExportHandOff?
    @Environment(\.requestReview) private var requestReview

    private var previewPhotos: [Capture] {
        Array(stay.captures.filter { options.phases.contains($0.phase) && $0.kind == .photo }.prefix(6))
    }

    var body: some View {
        Form {
            // Horizontal Claim Preset Pill Bar + Visual PDF Preview Card (Figma 10-export-proof.jpg)
            Section {
                VStack(alignment: .leading, spacing: BC.Space.md) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ExportOptions.Preset.allCases) { preset in
                                let active = options.preset == preset
                                let label = preset.titleKey.hasPrefix("export.") ? L(preset.titleKey) : preset.titleKey
                                Button {
                                    Haptics.selection()
                                    withAnimation(BC.Motion.snappySpring) {
                                        options.preset = preset
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        if active {
                                            Image(systemName: "checkmark")
                                                .font(.caption2.weight(.bold))
                                        }
                                        Text(verbatim: label)
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundStyle(active ? BC.Color.brand : BC.Color.labelSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(active ? BC.Color.brandSoft : BC.Color.bgSecondary, in: Capsule())
                                    .overlay(Capsule().stroke(active ? BC.Color.brand.opacity(0.35) : BC.Color.separator, lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    previewCard

                    Text(verbatim: L(options.preset.hintKey))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                .listRowBackground(Color.clear)
            }

            Section(L("export.include")) {
                ForEach(Phase.allCases) { phase in
                    Toggle(isOn: Binding(
                        get: { options.phases.contains(phase) },
                        set: { on in
                            Haptics.selection()
                            if on { options.phases.insert(phase) } else { options.phases.remove(phase) }
                        }
                    )) {
                        Text(verbatim: L(phase.labelKey))
                    }
                }
                Toggle(isOn: $options.perPhotoLog) {
                    Label {
                        Text(verbatim: L("export.perPhotoLog"))
                    } icon: {
                        SettingsIconBadge(symbol: "number", tint: BC.Color.brand)
                    }
                }
                Toggle(isOn: $options.videosAsLinks) {
                    Label {
                        Text(verbatim: L("export.videosAsLinks"))
                    } icon: {
                        SettingsIconBadge(symbol: "video.fill", tint: BC.Color.brand)
                    }
                }
                Toggle(isOn: $options.burnInStamp) {
                    Label {
                        Text(verbatim: L("settings.burnInTime"))
                    } icon: {
                        SettingsIconBadge(symbol: "clock.fill", tint: BC.Color.brand)
                    }
                }
            }

            Section(L("settings.branding")) {
                TextField(L("settings.inspector.placeholder"), text: $options.inspectorName)
                    .textInputAutocapitalization(.words)
            }

            Section {
                VStack(spacing: BC.Space.sm) {
                    Button {
                        build(.fullPacket)
                    } label: {
                        HStack {
                            if buildingContents == .fullPacket { ProgressView().tint(.white) }
                            if store.plan == nil { Image(systemName: "lock.fill") }
                            Text(verbatim: L("export.packet"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        build(.pdfOnly)
                    } label: {
                        HStack {
                            if buildingContents == .pdfOnly { ProgressView() }
                            Text(verbatim: L("export.pdfOnly"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryPillButtonStyle())
                }
                .disabled(building || options.phases.isEmpty || stay.captures.isEmpty)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(verbatim: L("export.packet.footer"))
            }

            if let output {
                Section(L("export.ready")) {
                    Button {
                        Haptics.tap()
                        saving = handOff(for: output)
                    } label: {
                        Label(L("export.saveToFiles"), systemImage: "folder")
                    }
                    Button {
                        Haptics.tap()
                        sharing = handOff(for: output)
                    } label: {
                        Label(L("export.share"), systemImage: "square.and.arrow.up")
                    }
                    if output.zip != nil {
                        ShareLink(item: output.pdf) {
                            Label(L("export.sharePDF"), systemImage: "doc.richtext")
                        }
                    }
                    Text(verbatim: L("export.savedInFiles"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .sheet(item: $sharing, onDismiss: askForReviewIfDue) { item in
            ActivitySheet(urls: item.urls, subject: item.subject)
                .ignoresSafeArea()
        }
        .sheet(item: $saving, onDismiss: askForReviewIfDue) { item in
            ExportDocumentPicker(urls: item.urls)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView().environmentObject(store)
        }
        .navigationTitle(L("export.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            options.burnInStamp = burnInTime
            options.inspectorName = savedInspectorName
        }
        .onChange(of: options.inspectorName) { _, newValue in
            savedInspectorName = newValue
        }
        .sensoryFeedback(.success, trigger: output?.pdf)
        .sensoryFeedback(trigger: errorMessage) { _, message in message == nil ? nil : .error }
        .alert(L("capture.error.title"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button(L("action.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var previewCard: some View {
        let filtered = stay.captures.filter { options.phases.contains($0.phase) }
        let photosCount = filtered.filter { $0.kind == .photo }.count
        let videosCount = filtered.filter { $0.kind == .video }.count
        let flaggedCount = filtered.filter(\.newDamage).count
        let safeTitle = stay.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let pdfFileName = "\(safeTitle.isEmpty ? "BeforeCam" : safeTitle)-proof.pdf"

        return HStack(spacing: BC.Space.md) {
            // Mini document card thumbnail preview
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: L("export.report.title"))
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: stay.name)
                    .font(.system(size: 7))
                    .foregroundStyle(BC.Color.labelSecondary)
                    .lineLimit(1)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2.5), count: 3), spacing: 2.5) {
                    ForEach(0..<6, id: \.self) { idx in
                        if idx < previewPhotos.count, let img = Thumbnails.image(for: previewPhotos[idx], maxPixel: 120) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 22)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                        } else {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(BC.Color.bgGrouped)
                                .frame(height: 22)
                        }
                    }
                }
            }
            .padding(8)
            .frame(width: 110)
            .background(BC.Color.bgSecondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BC.Color.separator, lineWidth: 0.8))
            .shadow(color: .black.opacity(0.06), radius: 8, y: 3)

            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: pdfFileName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(BC.Color.labelPrimary)
                    .lineLimit(2)

                Text(verbatim: "\(L("report.cover.photos")): \(Formatters.count(photosCount))"
                     + (videosCount > 0 ? " · \(L("capture.video")): \(Formatters.count(videosCount))" : "")
                     + (flaggedCount > 0 ? " · \(L("compare.newDamage")): \(Formatters.count(flaggedCount))" : ""))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)

                StatusPill(verbatim: L("seal.verified"), systemImage: "checkmark.shield.fill", tone: .sealed)
                    .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(BC.Space.md)
        .surfaceCard(radius: BC.Radius.lg)
    }

    private func handOff(for output: ReportBuilder.Output) -> ExportHandOff {
        ExportHandOff(urls: [output.primary], subject: L("export.report.title") + " · " + stay.name)
    }

    private func build(_ contents: ExportOptions.Contents) {
        Haptics.tap()
        // Exporting is where the free first proof meets the plans.
        guard store.plan != nil else {
            showingPaywall = true
            return
        }
        building = true
        buildingContents = contents
        output = nil
        var request = options
        request.contents = contents
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            do {
                let built = try ReportBuilder.build(stay: stay, options: request)
                output = built
                Haptics.success()
                ReviewPrompt.noteSuccess()
                // Straight to the share sheet, which also offers Save to Files, Drive, Mail and Gmail.
                sharing = handOff(for: built)
            } catch {
                Haptics.error()
                errorMessage = error.localizedDescription
            }
            building = false
            buildingContents = nil
        }
    }

    /// The rating prompt is only ever raised here: after a claim packet or report was really exported
    /// and the hand-off sheet has closed. Never on launch, and at most once per app version.
    private func askForReviewIfDue() {
        guard ReviewPrompt.isDue else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard sharing == nil, saving == nil else { return }
            ReviewPrompt.markAsked()
            requestReview()
        }
    }
}

/// What gets handed to the share sheet or the Files picker.
struct ExportHandOff: Identifiable, Equatable {
    let id = UUID()
    let urls: [URL]
    let subject: String
}

/// Decides when asking for a rating is fair: only after a real success, and once per version.
enum ReviewPrompt {
    private static let successKey = "reviewSuccessCount_v1"
    private static let askedVersionKey = "reviewAskedVersion_v1"

    static func noteSuccess(defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: successKey) + 1, forKey: successKey)
    }

    static func shouldAsk(successes: Int, askedVersion: String?, currentVersion: String) -> Bool {
        successes >= 1 && askedVersion != currentVersion
    }

    static var isDue: Bool {
        let defaults = UserDefaults.standard
        return shouldAsk(successes: defaults.integer(forKey: successKey),
                     askedVersion: defaults.string(forKey: askedVersionKey),
                     currentVersion: DeviceInfo.appVersion)
    }

    static func markAsked(defaults: UserDefaults = .standard) {
        defaults.set(DeviceInfo.appVersion, forKey: askedVersionKey)
    }
}

/// The system share sheet (AirDrop, Mail, Gmail, Drive, Dropbox, Save to Files).
struct ActivitySheet: UIViewControllerRepresentable {
    let urls: [URL]
    let subject: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        controller.setValue(subject, forKey: "subject")
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// The system Files picker in export mode. It saves a copy to iCloud Drive, On My iPhone, Google Drive
/// or any other provider installed on the phone, without the app ever signing in to anything.
struct ExportDocumentPicker: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        controller.shouldShowFileExtensions = true
        return controller
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

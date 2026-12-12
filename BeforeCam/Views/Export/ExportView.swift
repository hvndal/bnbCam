import SwiftUI

/// Builds the executive forensic proof report (PDF + originals + manifest) with Figma 10 visual preview.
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

                    Text(verbatim: L(presetHintKey))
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

            Section("Report Branding") {
                TextField("Inspector or company name (optional)", text: $options.inspectorName)
                    .textInputAutocapitalization(.words)
            }

            Section {
                Button(action: build) {
                    HStack {
                        if building { ProgressView().tint(.white) }
                        if store.plan == nil { Image(systemName: "lock.fill") }
                        Text(verbatim: L("export.create.gmail"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(building || options.phases.isEmpty || stay.captures.isEmpty)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(verbatim: L("export.footer"))
            }

            if let output {
                Section(L("export.ready")) {
                    ShareLink(item: output.pdf) {
                        Label(L("export.sharePDF"), systemImage: "doc.richtext")
                    }
                    if let zip = output.zip {
                        ShareLink(item: zip) {
                            Label(L("export.shareZip"), systemImage: "doc.zipper")
                        }
                    }
                    Text(verbatim: L("export.savedInFiles"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView(reason: .export).environmentObject(store)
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

                Text(verbatim: "\(photosCount) photo\(photosCount == 1 ? "" : "s")"
                     + (videosCount > 0 ? " · \(videosCount) video\(videosCount == 1 ? "" : "s")" : "")
                     + (flaggedCount > 0 ? " · \(flaggedCount) flagged" : ""))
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

    private var presetHintKey: String {
        switch options.preset {
        case .airbnb: "export.hint.airbnb"
        case .booking: "export.hint.booking"
        case .vrbo: "export.hint.vrbo"
        case .deposit: "export.hint.deposit"
        }
    }

    private func build() {
        Haptics.tap()
        // Exporting is where the free first proof meets the plans (with the 7-day trial).
        guard store.plan != nil else {
            showingPaywall = true
            return
        }
        building = true
        output = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            do {
                output = try ReportBuilder.build(stay: stay, options: options)
                if let output {
                    Haptics.success()
                    present(output)
                }
            } catch {
                Haptics.error()
                errorMessage = error.localizedDescription
            }
            building = false
        }
    }

    /// Opens the system share sheet with the PDF and the zip, so Gmail, Mail, Files, Drive or Dropbox can take them.
    private func present(_ output: ReportBuilder.Output) {
        var items: [Any] = [output.pdf]
        if let zip = output.zip { items.append(zip) }
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.setValue(L("export.report.title") + " · " + stay.name, forKey: "subject")
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              var top = scene.keyWindow?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        controller.popoverPresentationController?.sourceView = top.view
        top.present(controller, animated: true)
    }
}

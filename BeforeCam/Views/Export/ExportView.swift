import SwiftUI

/// Builds the executive forensic proof report (PDF + originals + manifest) and hands it to the share sheet.
struct ExportView: View {
    let stay: Stay

    @AppStorage("burnInTime") private var burnInTime = true
    @AppStorage("inspectorName") private var savedInspectorName = ""
    @State private var options = ExportOptions()
    @State private var building = false
    @State private var output: ReportBuilder.Output?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                summary
            }

            Section(L("export.preset")) {
                Picker(L("export.preset"), selection: $options.preset) {
                    ForEach(ExportOptions.Preset.allCases) { preset in
                        Text(verbatim: preset.titleKey.hasPrefix("export.") ? L(preset.titleKey) : preset.titleKey).tag(preset)
                    }
                }
                .pickerStyle(.menu)
                Text(verbatim: L(presetHintKey))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                TextField("Inspector or company name (optional)", text: $options.inspectorName)
                    .textInputAutocapitalization(.words)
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
                Toggle(L("export.perPhotoLog"), isOn: $options.perPhotoLog)
                Toggle(L("export.videosAsLinks"), isOn: $options.videosAsLinks)
                Toggle(L("settings.burnInTime"), isOn: $options.burnInStamp)
            }

            Section {
                Button(action: build) {
                    HStack {
                        if building { ProgressView().tint(.white) }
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

    private var summary: some View {
        let sealed = stay.chain.count
        let imported = stay.captures.count - sealed
        let flagged = stay.captures.filter(\.newDamage).count
        return HStack(spacing: BC.Space.md) {
            Image(systemName: "checkmark.shield.fill")
                .font(.title2)
                .foregroundStyle(BC.Color.sealed)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stay.name).font(.headline)
                Text(verbatim: "\(sealed) · \(L("seal.sealed"))"
                     + (imported > 0 ? "  ·  \(imported) \(L("seal.imported"))" : "")
                     + (flagged > 0 ? "  ·  \(flagged) \(L("compare.newDamage"))" : ""))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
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

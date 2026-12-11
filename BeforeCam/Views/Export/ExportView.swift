import SwiftUI

/// Builds the proof report (PDF + originals + manifest) and hands it to the share sheet.
struct ExportView: View {
    let stay: Stay

    @AppStorage("burnInTime") private var burnInTime = true
    @State private var options = ExportOptions()
    @State private var building = false
    @State private var output: ReportBuilder.Output?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                summary
            }

            Section("export.preset") {
                Picker("export.preset", selection: $options.preset) {
                    ForEach(ExportOptions.Preset.allCases) { preset in
                        Text(LocalizedStringKey(preset.titleKey)).tag(preset)
                    }
                }
                .pickerStyle(.menu)
                Text(LocalizedStringKey(presetHintKey))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("export.include") {
                ForEach(Phase.allCases) { phase in
                    Toggle(isOn: Binding(
                        get: { options.phases.contains(phase) },
                        set: { on in if on { options.phases.insert(phase) } else { options.phases.remove(phase) } }
                    )) {
                        Text(phase.label)
                    }
                }
                Toggle("export.perPhotoLog", isOn: $options.perPhotoLog)
                Toggle("export.videosAsLinks", isOn: $options.videosAsLinks)
                Toggle("settings.burnInTime", isOn: $options.burnInStamp)
            }

            Section {
                Button(action: build) {
                    HStack {
                        if building { ProgressView().tint(.white) }
                        Text("export.create.gmail")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(building || options.phases.isEmpty || stay.captures.isEmpty)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text("export.footer")
            }

            if let output {
                Section("export.ready") {
                    ShareLink(item: output.pdf) {
                        Label("export.sharePDF", systemImage: "doc.richtext")
                    }
                    if let zip = output.zip {
                        ShareLink(item: zip) {
                            Label("export.shareZip", systemImage: "doc.zipper")
                        }
                    }
                    Text("export.savedInFiles")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("export.title")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { options.burnInStamp = burnInTime }
        .sensoryFeedback(.success, trigger: output?.pdf)
        .sensoryFeedback(trigger: errorMessage) { _, message in message == nil ? nil : .error }
        .alert("capture.error.title", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("action.ok", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var summary: some View {
        let sealed = stay.chain.count
        let imported = stay.captures.count - sealed
        return HStack(spacing: BC.Space.md) {
            Image(systemName: "checkmark.shield.fill")
                .font(.title2)
                .foregroundStyle(BC.Color.sealed)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stay.name).font(.headline)
                Text(verbatim: "\(sealed) · \(L("seal.sealed"))" + (imported > 0 ? "  \(imported) · \(L("seal.imported"))" : ""))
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
        building = true
        output = nil
        Task { @MainActor in
            // Give the button a frame to show progress before the synchronous render.
            try? await Task.sleep(for: .milliseconds(50))
            do {
                output = try ReportBuilder.build(stay: stay, options: options)
                if let output { present(output) }
            } catch {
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

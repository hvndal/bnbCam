import AVKit
import SwiftData
import SwiftUI

/// One photo or video with everything recorded at the moment it was taken.
struct EvidenceDetailView: View {
    @Bindable var capture: Capture

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var check: SealCheck?
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var sharing = false
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                media
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                HStack {
                    statusPill
                    Spacer()
                    if !capture.imported {
                        Button("seal.verify") { check = Sealer.verify(capture) }
                            .font(.subheadline.weight(.semibold))
                    }
                }
                if let check { checkResult(check) }
            }
            .sensoryFeedback(trigger: check) { _, result in
                guard let result else { return nil }
                return result == .valid ? .success : .error
            }

            Section("evidence.details") {
                row("meta.captured", value: Formatters.stamp(capture.capturedAt, timeZoneID: capture.timeZoneID))
                if let room = capture.room {
                    row("evidence.room", value: room.displayName)
                }
                LabeledContent("evidence.phase") { Text(capture.phase.label) }
                if let lat = capture.latitude, let lon = capture.longitude {
                    row("meta.location", value: Formatters.coordinate(lat, lon)
                        + (capture.horizontalAccuracy.map { String(format: " ±%.0f m", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? ""))
                } else {
                    LabeledContent("meta.location") { Text("evidence.noLocation").foregroundStyle(.secondary) }
                }
                if let heading = capture.heading {
                    row("meta.heading", value: Formatters.heading(heading))
                }
                row("meta.device", value: "\(capture.deviceModel) · \(capture.systemVersion)")
                if !capture.imported {
                    row("evidence.sequence", value: "#\(capture.sequence)")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("meta.hash").font(.subheadline)
                    Text(verbatim: capture.fileHash)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Section {
                Toggle("compare.newDamage", isOn: $capture.newDamage)
                TextField("evidence.note.placeholder", text: $capture.note, axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                Text("evidence.note")
            } footer: {
                Text("evidence.note.footer")
            }

            if capture.imported {
                Section {
                    Button("evidence.delete", role: .destructive) { confirmDelete = true }
                }
            } else {
                Section {
                } footer: {
                    Text("evidence.delete.sealedFooter")
                }
            }
        }
        .navigationTitle(capture.room?.displayName ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: capture.fileURL) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .task { await load() }
        .onDisappear { try? modelContext.save() }
        .confirmationDialog("evidence.delete", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("evidence.delete", role: .destructive, action: delete)
        }
    }

    @ViewBuilder private var media: some View {
        switch capture.kind {
        case .photo:
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
            } else {
                RoundedRectangle(cornerRadius: BC.Radius.md)
                    .fill(BC.Color.bgGrouped)
                    .frame(height: 280)
                    .overlay { ProgressView() }
            }
        case .video:
            VideoPlayer(player: player)
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: BC.Radius.md))
        }
    }

    private var statusPill: some View {
        Group {
            if capture.imported {
                StatusPill(text: "seal.imported", systemImage: "photo.badge.plus", tone: .neutral)
            } else {
                StatusPill(text: "seal.sealedOnDevice", systemImage: "checkmark.shield.fill", tone: .sealed)
            }
        }
    }

    @ViewBuilder private func checkResult(_ check: SealCheck) -> some View {
        switch check {
        case .valid:
            Label("seal.verified", systemImage: "checkmark.seal.fill").foregroundStyle(BC.Color.sealed)
        case .fileChanged:
            Label("seal.fileChanged", systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        case .fileMissing:
            Label("seal.fileMissing", systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        case .chainBroken, .notSealed:
            Label("seal.broken", systemImage: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
        }
    }

    private func row(_ title: LocalizedStringKey, value: String) -> some View {
        LabeledContent(title) {
            Text(verbatim: value).multilineTextAlignment(.trailing)
        }
    }

    private func load() async {
        switch capture.kind {
        case .photo:
            let url = capture.fileURL
            image = await Task.detached(priority: .userInitiated) {
                guard let data = try? Data(contentsOf: url) else { return nil as UIImage? }
                return UIImage(data: data)
            }.value
        case .video:
            player = AVPlayer(url: capture.fileURL)
        }
    }

    private func delete() {
        guard capture.imported else { return }
        EvidenceStore.shared.delete(fileName: capture.fileName)
        modelContext.delete(capture)
        try? modelContext.save()
        dismiss()
    }
}

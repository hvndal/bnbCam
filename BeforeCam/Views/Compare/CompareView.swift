import SwiftUI

/// Check-in next to check-out, room by room, so changes are easy to spot.
struct CompareView: View {
    let stay: Stay
    @State private var onlyDamage = false

    var body: some View {
        List {
            Section {
                Toggle("compare.onlyDamage", isOn: $onlyDamage)
            }
            ForEach(stay.orderedRooms) { room in
                let before = stay.captures(in: room, phase: .checkIn)
                let after = filtered(stay.captures(in: room, phase: .checkOut) + stay.captures(in: room, phase: .incident))
                if !(onlyDamage && after.isEmpty) {
                    Section {
                        CompareRow(before: onlyDamage ? [] : before, after: after)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    } header: {
                        Label { Text(verbatim: room.displayName) } icon: { Image(systemName: room.symbol) }
                    }
                }
            }
        }
        .navigationTitle("compare.title")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func filtered(_ captures: [Capture]) -> [Capture] {
        onlyDamage ? captures.filter(\.newDamage) : captures
    }
}

private struct CompareRow: View {
    let before: [Capture]
    let after: [Capture]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            column(title: "checklist.checkin", captures: before)
            column(title: "checklist.checkout", captures: after)
        }
    }

    private func column(title: LocalizedStringKey, captures: [Capture]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if captures.isEmpty {
                RoundedRectangle(cornerRadius: BC.Radius.sm)
                    .strokeBorder(BC.Color.separator, style: StrokeStyle(lineWidth: 1, dash: [4]))
                    .frame(height: 110)
                    .overlay { Text("room.notCaptured").font(.caption).foregroundStyle(.secondary) }
            } else {
                ForEach(captures) { capture in
                    NavigationLink { EvidenceDetailView(capture: capture) } label: {
                        CompareTile(capture: capture)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct CompareTile: View {
    let capture: Capture

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .frame(height: 110)
                .overlay {
                    if let image = Thumbnails.image(for: capture, maxPixel: 400) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        BC.Color.bgGrouped
                    }
                }
                .clipped()
            HStack(spacing: 4) {
                if capture.kind == .video { Image(systemName: "play.fill") }
                Text(verbatim: Formatters.dateTime.string(from: capture.capturedAt))
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(4)
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
            .padding(4)
        }
        .clipShape(RoundedRectangle(cornerRadius: BC.Radius.sm, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if capture.newDamage {
                StatusPill(text: "compare.newDamage", systemImage: "exclamationmark.triangle.fill", tone: .danger)
                    .padding(4)
            }
        }
    }
}

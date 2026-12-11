import SwiftData
import SwiftUI

/// Every capture across all stays, newest first, grouped by day.
struct EvidenceTimelineView: View {
    @Query(sort: \Capture.capturedAt, order: .reverse) private var captures: [Capture]
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            Group {
                if captures.isEmpty {
                    ScrollView {
                        VStack(spacing: BC.Space.md) {
                            IllustrationStage(imageName: "IllustrationCameraLens", size: 210)
                                .padding(.top, BC.Space.xxl)
                            Text(verbatim: L("timeline.empty.title"))
                                .font(.title2.bold())
                                .foregroundStyle(BC.Color.labelPrimary)
                            Text(verbatim: L("timeline.empty.body"))
                                .font(.subheadline)
                                .foregroundStyle(BC.Color.labelSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, BC.Space.xl)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 120)
                        .softReveal(revealed, delay: 0.06)
                    }
                    .background(BC.Color.bgPrimary)
                } else {
                    List {
                        ForEach(days, id: \.self) { day in
                            Section {
                                ForEach(captures(on: day)) { capture in
                                    NavigationLink { EvidenceDetailView(capture: capture) } label: {
                                        TimelineRow(capture: capture)
                                    }
                                }
                            } header: {
                                Text(verbatim: Formatters.date.string(from: day))
                            }
                        }
                    }
                }
            }
            .navigationTitle(L("tab.timeline"))
            .onAppear { revealed = true }
        }
    }

    private var days: [Date] {
        var seen = Set<Date>()
        return captures.map { Calendar.current.startOfDay(for: $0.capturedAt) }.filter { seen.insert($0).inserted }
    }

    private func captures(on day: Date) -> [Capture] {
        captures.filter { Calendar.current.isDate($0.capturedAt, inSameDayAs: day) }
    }
}

private struct TimelineRow: View {
    let capture: Capture

    var body: some View {
        HStack(spacing: BC.Space.sm) {
            CaptureThumb(capture: capture, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: [capture.stay?.name, capture.room?.displayName].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle().fill(capture.phase.tint).frame(width: 7, height: 7)
                    Text(verbatim: L(capture.phase.labelKey))
                    Text(verbatim: capture.capturedAt.formatted(date: .omitted, time: .shortened))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if capture.newDamage {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(BC.Color.danger)
            } else if capture.imported {
                Image(systemName: "photo.badge.plus").foregroundStyle(.secondary)
            } else {
                Image(systemName: "checkmark.shield.fill").foregroundStyle(BC.Color.sealed)
            }
        }
    }
}

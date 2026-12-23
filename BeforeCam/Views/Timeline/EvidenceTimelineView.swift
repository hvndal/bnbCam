import SwiftData
import SwiftUI

/// Rich chronological activity feed matching Figma 08 Timeline:
/// stay filter selector, amber incident callout banner, and grouped sealed event cards with thumbnail strips.
struct EvidenceTimelineView: View {
    @Binding var path: NavigationPath

    init(path: Binding<NavigationPath> = .constant(NavigationPath())) {
        _path = path
    }

    @Query(sort: \Capture.capturedAt, order: .reverse) private var captures: [Capture]
    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @State private var selectedStayID: UUID?
    @State private var revealed = false

    private var filteredCaptures: [Capture] {
        guard let selectedStayID else { return captures }
        return captures.filter { $0.stay?.id == selectedStayID }
    }

    private var activeStay: Stay? {
        if let selectedStayID {
            return stays.first { $0.id == selectedStayID }
        }
        return stays.first(where: { $0.bucket() == .now }) ?? stays.first
    }

    private var incidentCaptures: [Capture] {
        filteredCaptures.filter { $0.phase == .incident || $0.newDamage }
    }

    private struct TimelineGroup: Identifiable {
        let id: String
        let day: Date
        let stay: Stay?
        let phase: Phase
        let captures: [Capture]

        var latestDate: Date { captures.first?.capturedAt ?? day }
        var hasDamage: Bool { phase == .incident || captures.contains(where: \.newDamage) }
        var hasGPS: Bool { captures.contains(where: \.hasLocation) }
        var notePreview: String? {
            captures.first(where: { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.note
        }
    }

    private var groupedEvents: [TimelineGroup] {
        let cal = Calendar.current
        var buckets: [String: [Capture]] = [:]
        var orderedKeys: [String] = []
        for capture in filteredCaptures {
            let day = cal.startOfDay(for: capture.capturedAt)
            let stayID = capture.stay?.id.uuidString ?? "none"
            let key = "\(Int(day.timeIntervalSince1970))|\(stayID)|\(capture.phaseRaw)"
            if buckets[key] == nil {
                orderedKeys.append(key)
            }
            buckets[key, default: []].append(capture)
        }
        return orderedKeys.compactMap { key in
            guard let list = buckets[key], let first = list.first else { return nil }
            let day = cal.startOfDay(for: first.capturedAt)
            return TimelineGroup(id: key, day: day, stay: first.stay, phase: first.phase, captures: list)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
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
                    .brandCanvas()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: BC.Space.md) {
                            if !stays.isEmpty {
                                stayFilterPill
                            }

                            if !incidentCaptures.isEmpty, let targetStay = incidentCaptures.first?.stay ?? activeStay {
                                incidentBanner(count: incidentCaptures.count, stay: targetStay)
                            }

                            ForEach(Array(groupedEvents.enumerated()), id: \.element.id) { index, group in
                                timelineRow(group: group, isLast: index == groupedEvents.count - 1)
                            }
                        }
                        .padding(.horizontal, BC.Space.md)
                        .padding(.top, BC.Space.xs)
                        .padding(.bottom, 124)
                    }
                    .brandCanvas()
                }
            }
            .navigationTitle(L("tab.timeline"))
            .onAppear { revealed = true }
        }
    }

    // MARK: - Filter Pill & Incident Banner

    private var stayFilterPill: some View {
        Menu {
            Button {
                Haptics.selection()
                selectedStayID = nil
            } label: {
                Label(L("timeline.allStays"), systemImage: selectedStayID == nil ? "checkmark" : "square.stack")
            }
            Divider()
            ForEach(stays) { stay in
                Button {
                    Haptics.selection()
                    selectedStayID = stay.id
                } label: {
                    Label(stay.name, systemImage: selectedStayID == stay.id ? "checkmark" : stay.type.symbol)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "house")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BC.Color.brand)
                Text(verbatim: selectedStayID.flatMap { id in stays.first { $0.id == id }?.name } ?? L("timeline.allStays"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Image(systemName: "chevron.forward")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(BC.Color.labelTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .surfaceCard(radius: 18)
        }
    }

    private func incidentBanner(count: Int, stay: Stay) -> some View {
        HStack(spacing: BC.Space.sm) {
            Image(systemName: "rectangle.split.2x1")
                .font(.title3)
                .foregroundStyle(BC.Color.warning)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(L("timeline.incident")): \(Formatters.count(count))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(BC.Color.labelPrimary)
                Text(verbatim: L("timeline.compare.sub"))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)
            }

            Spacer(minLength: 4)

            NavigationLink {
                CompareView(stay: stay)
            } label: {
                Text(verbatim: L("timeline.compare"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(BC.Color.labelPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(BC.Color.bgSecondary, in: Capsule())
                    .overlay(Capsule().stroke(BC.Color.separator, lineWidth: 0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(BC.Space.md)
        .background(BC.Color.warningSoft, in: RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                .stroke(BC.Color.warning.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Left-Rail Grouped Card

    private func timelineRow(group: TimelineGroup, isLast: Bool) -> some View {
        let tint: Color = group.hasDamage ? BC.Color.warning : group.phase.tint
        let symbol: String = group.hasDamage ? "exclamationmark.triangle.fill" : (group.phase == .checkIn ? "checkmark.shield.fill" : "door.right.hand.open")
        let photoCount = group.captures.filter { $0.kind == .photo }.count
        let videoCount = group.captures.filter { $0.kind == .video }.count

        var subParts: [String] = []
        if photoCount > 0 { subParts.append("\(L("report.cover.photos")): \(Formatters.count(photoCount))") }
        if videoCount > 0 { subParts.append("\(L("capture.video")): \(Formatters.count(videoCount))") }
        if group.hasGPS { subParts.append("GPS ✓") }

        let headingTitle: String = {
            if let note = group.notePreview, group.hasDamage {
                return "\(L(group.phase.labelKey)): \(note)"
            }
            let stayTitle = group.stay?.name
            let base = "\(L(group.phase.labelKey)) \(group.captures.allSatisfy(\.imported) ? "" : L("seal.sealed").lowercased())"
            return stayTitle.map { "\(base) · \($0)" } ?? base
        }()

        return HStack(alignment: .top, spacing: BC.Space.sm) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(tint)
                        .frame(width: 32, height: 32)
                    Image(systemName: symbol)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                }
                if !isLast {
                    Rectangle()
                        .fill(BC.Color.separator)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 32)

            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: Formatters.dateTime.string(from: group.latestDate))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)

                Text(verbatim: headingTitle)
                    .font(.headline)
                    .foregroundStyle(BC.Color.labelPrimary)
                    .lineLimit(2)

                Text(verbatim: subParts.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(BC.Color.labelSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(group.captures) { capture in
                            NavigationLink {
                                EvidenceDetailView(capture: capture)
                            } label: {
                                CaptureThumb(capture: capture, size: 74)
                                    .accessibilityLabel(Text(verbatim: "\(capture.placeTitle), \(Formatters.dateTime.string(from: capture.capturedAt))"))
                                    .overlay(alignment: .bottomTrailing) {
                                        if capture.newDamage {
                                            Image(systemName: "exclamationmark.triangle.fill")
                                                .font(.caption2)
                                                .foregroundStyle(.white)
                                                .padding(4)
                                                .background(BC.Color.danger, in: Circle())
                                                .padding(4)
                                        }
                                    }
                            }
                            .buttonStyle(PressableCardStyle())
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(BC.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard(radius: BC.Radius.lg)
        }
    }
}

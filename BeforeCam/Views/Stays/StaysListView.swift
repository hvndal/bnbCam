import SwiftData
import SwiftUI

struct StaysListView: View {
    private enum StayRoute: Hashable {
        case compare(Stay)
        case export(Stay)
    }

    @Binding var path: NavigationPath

    init(path: Binding<NavigationPath> = .constant(NavigationPath())) {
        _path = path
    }

    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var languageManager: LanguageManager

    @State private var searchText = ""
    @State private var showingNewStay = false
    @State private var showingPaywall = false
    /// What the camera opens with. One value, so it can never open with half of an older one.
    private struct CameraRequest: Identifiable {
        let id = UUID()
        var stay: Stay?
        var phase: Phase = .checkIn
        var freeform = false
    }
    @State private var cameraRequest: CameraRequest?
    /// Set by the New stay sheet, opened once that sheet has closed.
    @State private var cameraAfterSheet: CameraRequest?
    @State private var stayToDelete: Stay?
    @State private var revealed = false
    @AppStorage("guideHidden_v1") private var guideHidden = false
    @AppStorage("guideReportOpened_v1") private var guideReportOpened = false
    @AppStorage(ReminderScheduler.cleanupKey) private var cleanupDays = 0

    private var filteredStays: [Stay] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return stays }
        return stays.filter { stay in
            stay.name.lowercased().contains(q)
            || L(stay.type.labelKey).lowercased().contains(q)
            || stay.rooms.contains { $0.displayName.lowercased().contains(q) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: BC.Space.md) {
                    if let banner = latestSealBanner {
                        banner
                            .softReveal(revealed, delay: 0.04, offsetY: 12)
                    }
                    // With nothing here yet the empty state is the guide. Two sets of the same buttons would compete.
                    if !guideHidden && !stays.isEmpty {
                        GettingStartedGuide(
                            hasPlace: !stays.isEmpty,
                            hasPhotos: stays.contains { !$0.captures.isEmpty },
                            reportOpened: guideReportOpened,
                            onAddPlace: { startNewStay() },
                            onTakePhotos: {
                                let places = stays.filter { !$0.isQuickCapture }
                                let stay = places.first(where: { $0.bucket() == .now }) ?? places.first
                                cameraRequest = CameraRequest(stay: stay, phase: stay?.suggestedPhase() ?? .checkIn)
                            },
                            onSendReport: {
                                if let stay = stays.first(where: { !$0.captures.isEmpty }) {
                                    guideReportOpened = true
                                    path.append(StayRoute.export(stay))
                                }
                            },
                            onHide: { withAnimation(BC.Motion.gentleSpring) { guideHidden = true } }
                        )
                        .softReveal(revealed, delay: 0.05, offsetY: 14)
                    }
                    if stays.isEmpty {
                        EmptyStaysView(
                            onNew: { startNewStay() },
                            onCamera: {
                                Haptics.tap()
                                cameraRequest = CameraRequest(freeform: true)
                            }
                        )
                        .softReveal(revealed, delay: 0.06, offsetY: 16)
                    } else if filteredStays.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                            .padding(.top, BC.Space.xl)
                    }
                    section(L("stays.section.now"), filteredStays.filter { $0.bucket() == .now })
                    section(L("stays.section.upcoming"), filteredStays.filter { $0.bucket() == .upcoming }.sorted { $0.checkIn < $1.checkIn })
                    section(L("stays.section.past"), filteredStays.filter { $0.bucket() == .past })
                    if !stays.isEmpty && searchText.isEmpty {
                        AddPlaceCard { startNewStay() }
                            .padding(.top, BC.Space.xs)
                    }
                }
                .padding(.horizontal, BC.Space.md)
                .padding(.top, BC.Space.xs)
                .padding(.bottom, 124)
            }
            // Brand canvas: gradient with a slow glow, and grain. Plain bgPrimary under Reduce Transparency.
            .brandCanvas()
            .navigationTitle(L("tab.stays"))
            .searchable(text: $searchText, prompt: Text(verbatim: L("stays.search")))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { startNewStay() } label: {
                        Image(systemName: "plus")
                    }
                    .tint(BC.Color.brand)
                    .accessibilityLabel(Text(verbatim: L("stays.new")))
                }
            }
            .sheet(isPresented: $showingNewStay, onDismiss: {
                cameraRequest = cameraAfterSheet
                cameraAfterSheet = nil
            }) {
                NewStaySheet { created in
                    // Focused and free-form stays have nothing to set up, so the camera is the next step.
                    if created.scope != .wholeProperty {
                        cameraAfterSheet = CameraRequest(stay: created, phase: created.suggestedPhase(),
                                                         freeform: created.scope == .freeform)
                    }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
            .fullScreenCover(item: $cameraRequest) { request in
                CaptureView(stay: request.stay, phase: request.phase, freeform: request.freeform)
                    .environmentObject(store)
            }
            .task(id: cleanupDays) { await ReminderScheduler.resync(stays) }
            .navigationDestination(for: Stay.self) { StayDetailView(stay: $0) }
            .navigationDestination(for: StayRoute.self) { route in
                switch route {
                case .compare(let stay): CompareView(stay: stay)
                case .export(let stay): ExportView(stay: stay)
                }
            }
            .confirmationDialog(
                L("stay.delete"),
                isPresented: Binding(get: { stayToDelete != nil }, set: { if !$0 { stayToDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button(L("stay.delete"), role: .destructive) {
                    if let target = stayToDelete {
                        deleteStay(target)
                    }
                    stayToDelete = nil
                }
            } message: {
                Text(verbatim: L("stay.delete.message"))
            }
            .onAppear { revealed = true }
        }
    }

    /// Without a plan there is nothing to add a stay to, so the plans come first.
    private func startNewStay() {
        Haptics.tap()
        if store.plan == nil { showingPaywall = true } else { showingNewStay = true }
    }

    private func deleteStay(_ stay: Stay) {
        ReminderScheduler.cancel(for: stay.id)
        CapturePipeline.shared.journal.discard(stayID: stay.id)
        for capture in stay.captures { EvidenceStore.shared.deleteFiles(of: capture) }
        modelContext.delete(stay)
        try? modelContext.save()
        Haptics.warning()
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [Stay]) -> some View {
        if !items.isEmpty {
            Text(verbatim: title)
                .font(.title3.bold())
                .padding(.top, BC.Space.xs)
            ForEach(items) { stay in
                NavigationLink(value: stay) {
                    StayCard(
                        stay: stay,
                        onLaunchCamera: { phase in
                            Haptics.tap()
                            cameraRequest = CameraRequest(stay: stay, phase: phase)
                        },
                        onCompare: {
                            Haptics.tap()
                            path.append(StayRoute.compare(stay))
                        },
                        onExport: {
                            Haptics.tap()
                            path.append(StayRoute.export(stay))
                        },
                        onDelete: {
                            Haptics.warning()
                            stayToDelete = stay
                        }
                    )
                }
                .buttonStyle(PressableCardStyle())
                .cardScrollFade()
                // Press and hold a card for the same Remove as the ··· menu, so it is hard to miss.
                .contextMenu {
                    Button(role: .destructive) {
                        Haptics.warning()
                        stayToDelete = stay
                    } label: {
                        Label(L("stay.delete"), systemImage: "trash")
                    }
                }
            }
        }
    }

    /// Green banner for the most recent sealed check-in, as in the design.
    private var latestSealBanner: AnyView? {
        guard let stay = stays.first(where: { $0.bucket() == .now && !$0.isQuickCapture }),
              let last = stay.captures.filter({ $0.phase == .checkIn && !$0.imported }).max(by: { $0.capturedAt < $1.capturedAt }) else { return nil }
        return AnyView(
            NavigationLink(value: stay) {
                HStack(spacing: BC.Space.sm) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.title2)
                        .foregroundStyle(BC.Color.sealed)
                        .symbolEffect(.bounce, value: revealed)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(L("seal.sealed")) · \(L("checklist.checkin")) · \(Formatters.dateTime.string(from: last.capturedAt))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(BC.Color.labelPrimary)
                        Text(verbatim: "\(L("checklist.checkout")) · \(Formatters.date.string(from: stay.checkOut))")
                            .font(.caption)
                            .foregroundStyle(BC.Color.labelSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(BC.Color.sealed)
                }
                .padding(BC.Space.md)
                .background(BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous)
                        .stroke(BC.Color.sealed.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(PressableCardStyle())
        )
    }
}

struct StayCard: View {
    let stay: Stay
    var onLaunchCamera: ((Phase) -> Void)? = nil
    var onCompare: (() -> Void)? = nil
    var onExport: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private var nights: Int {
        let cal = Calendar.current
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: stay.checkIn), to: cal.startOfDay(for: stay.checkOut)).day ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .top) {
                cover
                    .frame(height: 158)
                    .frame(maxWidth: .infinity)
                    .clipped()

                HStack(alignment: .top) {
                    HStack(spacing: 6) {
                        Label(L(stay.type.labelKey), systemImage: stay.type.symbol)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .glassCard(radius: 14)

                        if stay.scope == .specificArea {
                            Label(L("scope.area"), systemImage: "scope")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(BC.Color.brand)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .glassCard(radius: 14)
                        }
                    }

                    Spacer()

                    if onLaunchCamera != nil {
                        Menu {
                            Button {
                                onLaunchCamera?(.checkIn)
                            } label: {
                                Label(L("stays.camera.checkin"), systemImage: "camera.fill")
                            }
                            Button {
                                onLaunchCamera?(.checkOut)
                            } label: {
                                Label(L("stays.camera.checkout"), systemImage: "checkmark.circle")
                            }
                            Button {
                                onCompare?()
                            } label: {
                                Label(L("compare.title"), systemImage: "rectangle.split.2x1")
                            }
                            Button {
                                onExport?()
                            } label: {
                                Label(L("export.title"), systemImage: "square.and.arrow.up")
                            }
                            Divider()
                            Button(role: .destructive) {
                                onDelete?()
                            } label: {
                                Label(L("stay.delete"), systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(BC.Color.labelPrimary)
                                .frame(width: 44, height: 44)
                                .glassCard(radius: 22)
                                .contentShape(Circle())
                        }
                        .accessibilityLabel(Text(verbatim: stay.name))
                    }
                }
                .padding(BC.Space.sm)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: stay.name)
                    .font(.headline)
                    .foregroundStyle(BC.Color.labelPrimary)
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                    Text(verbatim: Formatters.dateRange(stay.checkIn, stay.checkOut))
                    if nights > 0 {
                        Image(systemName: "moon")
                            .accessibilityLabel(Text(verbatim: L("stays.nights")))
                        Text(verbatim: Formatters.count(nights))
                    }
                }
                .font(.footnote)
                .foregroundStyle(BC.Color.labelSecondary)

                HStack(spacing: 6) {
                    if !stay.chain.isEmpty {
                        StatusPill(verbatim: L("seal.sealed"), systemImage: "checkmark.shield.fill", tone: .sealed)
                    }
                    StatusPill(verbatim: L(stay.role.labelKey), systemImage: "person", tone: .neutral)
                    StatusPill(
                        verbatim: Formatters.count(stay.captures.count),
                        systemImage: "photo",
                        tone: .neutral
                    )
                }
                .padding(.top, 2)

                DeadlineBadges(stay: stay, compact: true)
            }
            .padding(BC.Space.md)
        }
        .surfaceCard(radius: BC.Radius.lg)
        .clipShape(RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 5)
    }

    @ViewBuilder
    private var cover: some View {
        if let first = stay.captures.filter({ $0.kind == .photo }).min(by: { $0.capturedAt < $1.capturedAt }),
           let image = Thumbnails.image(for: first, maxPixel: 800) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [BC.Color.brandSoft, BC.Color.bgGrouped],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: stay.scope == .wholeProperty ? stay.type.symbol : stay.scope.symbol)
                    .font(.system(size: 46))
                    .foregroundStyle(BC.Color.brand.opacity(0.65))
            }
        }
    }
}

private struct EmptyStaysView: View {
    var onNew: () -> Void
    var onCamera: () -> Void

    var body: some View {
        VStack(spacing: BC.Space.md) {
            // The first thing a new user sees in the app: the mascot on the cream page, no blue panel.
            VStack(spacing: BC.Space.md) {
                Image("WelcomeLady")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 210)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                StoreHeadline(title: L("stays.empty.title"), subtitle: L("stays.empty.body"), onRoyal: false)
            }
            .padding(.top, BC.Space.sm)

            VStack(spacing: BC.Space.sm) {
                // Pictures first: nothing has to be set up before the first one is safe.
                Button(action: onCamera) {
                    Label(L("stays.photoNow"), systemImage: "camera.fill")
                }
                .buttonStyle(PrimaryButtonStyle())

                Button(action: onNew) {
                    Label(L("stays.new"), systemImage: "plus")
                }
                .buttonStyle(SecondaryPillButtonStyle())
            }
            .padding(.top, BC.Space.xs)
        }
        .padding(.horizontal, BC.Space.lg)
        .padding(.vertical, BC.Space.xl)
        .frame(maxWidth: .infinity)
    }
}

/// Countdown badges for the two claim deadlines after check-out: the 14-day guest claim window and the
/// 30-day host damage-protection deadline (hosts ask the guest within 14 days and file with evidence within 30). Wording is generic; no booking platform is named.
struct DeadlineBadges: View {
    let stay: Stay
    var compact = false

    var body: some View {
        let open = stay.openDeadlines()
        if !open.isEmpty {
            HStack(spacing: 6) {
                ForEach(open, id: \.deadline.rawValue) { item in
                    StatusPill(
                        verbatim: "\(L(compact ? item.deadline.labelKey + ".short" : item.deadline.labelKey)) · \(Formatters.days(item.days))",
                        systemImage: item.deadline == .guestWindow ? "clock.badge.exclamationmark" : "shield.lefthalf.filled",
                        tone: item.days <= 3 ? .danger : (item.deadline == .guestWindow ? .warning : .brand)
                    )
                }
            }
            .padding(.top, 2)
        }
    }
}

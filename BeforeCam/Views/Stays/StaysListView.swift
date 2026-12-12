import SwiftData
import SwiftUI

struct StaysListView: View {
    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var showingNewStay = false
    @State private var showingPaywall = false
    @State private var showingPreviewCamera = false
    @State private var quickCameraStay: Stay?
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BC.Space.md) {
                    if let banner = latestSealBanner {
                        banner
                            .softReveal(revealed, delay: 0.04, offsetY: 12)
                    }
                    if stays.isEmpty {
                        EmptyStaysView(
                            onNew: { startNewStay() },
                            onCamera: {
                                Haptics.tap()
                                showingPreviewCamera = true
                            }
                        )
                        .softReveal(revealed, delay: 0.06, offsetY: 16)
                    }
                    section(L("stays.section.now"), stays.filter { $0.bucket() == .now })
                    section(L("stays.section.upcoming"), stays.filter { $0.bucket() == .upcoming }.sorted { $0.checkIn < $1.checkIn })
                    section(L("stays.section.past"), stays.filter { $0.bucket() == .past })
                }
                .padding(.horizontal, BC.Space.md)
                .padding(.top, BC.Space.xs)
                .padding(.bottom, 124)
            }
            .background(BC.Color.bgPrimary)
            .navigationTitle(L("tab.stays"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { startNewStay() } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(BC.Color.brandGradient, in: Circle())
                    }
                    .accessibilityLabel(Text(verbatim: L("stays.new")))
                }
            }
            .sheet(isPresented: $showingNewStay, onDismiss: {
                if quickCameraStay != nil {
                    showingPreviewCamera = true
                }
            }) {
                NewStaySheet { created in
                    if created.scope == .specificArea {
                        quickCameraStay = created
                    }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
            .fullScreenCover(isPresented: $showingPreviewCamera, onDismiss: {
                quickCameraStay = nil
            }) {
                let targetStay = quickCameraStay ?? stays.first
                CaptureView(stay: targetStay, phase: .checkIn, startRoom: targetStay?.orderedRooms.first)
                    .environmentObject(store)
            }
            .navigationDestination(for: Stay.self) { StayDetailView(stay: $0) }
            .onAppear { revealed = true }
        }
    }

    /// Without a plan there is nothing to add a stay to, so the plans come first.
    private func startNewStay() {
        Haptics.tap()
        if store.plan == nil { showingPaywall = true } else { showingNewStay = true }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [Stay]) -> some View {
        if !items.isEmpty {
            Text(verbatim: title)
                .font(.title3.bold())
                .padding(.top, BC.Space.xs)
            ForEach(items) { stay in
                NavigationLink(value: stay) { StayCard(stay: stay) }
                    .buttonStyle(.plain)
            }
        }
    }

    /// Green banner for the most recent sealed check-in, as in the design.
    private var latestSealBanner: AnyView? {
        guard let stay = stays.first(where: { $0.bucket() == .now }),
              let last = stay.captures.filter({ $0.phase == .checkIn && !$0.imported }).max(by: { $0.capturedAt < $1.capturedAt }) else { return nil }
        return AnyView(
            NavigationLink(value: stay) {
                HStack(spacing: BC.Space.sm) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.title2)
                        .foregroundStyle(BC.Color.sealed)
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
            .buttonStyle(.plain)
        )
    }
}

struct StayCard: View {
    let stay: Stay

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                cover
                    .frame(height: 158)
                    .frame(maxWidth: .infinity)
                    .clipped()
                HStack(spacing: 6) {
                    Label(L(stay.type.labelKey), systemImage: stay.type.symbol)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .glassCard(radius: 14)

                    if stay.scope == .specificArea {
                        Label("Specific Area", systemImage: "scope")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(BC.Color.brand)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .glassCard(radius: 14)
                    }
                }
                .padding(BC.Space.sm)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: stay.name)
                    .font(.headline)
                    .foregroundStyle(BC.Color.labelPrimary)
                Label(Formatters.dateRange(stay.checkIn, stay.checkOut), systemImage: "calendar")
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                HStack(spacing: 6) {
                    if stay.capturedRoomCount(for: .checkIn) > 0 {
                        StatusPill(verbatim: L("seal.sealed"), systemImage: "checkmark.shield.fill", tone: .sealed)
                    }
                    StatusPill(verbatim: L(stay.role.labelKey), systemImage: "person", tone: .neutral)
                    StatusPill(verbatim: String(stay.captures.count), systemImage: "photo", tone: .neutral)
                    if let days = stay.claimWindowDaysRemaining() {
                        StatusPill(verbatim: "\(days)d claim window", systemImage: "clock.badge.exclamationmark", tone: .warning)
                    }
                }
                .padding(.top, 2)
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
                Image(systemName: stay.scope == .specificArea ? "scope" : stay.type.symbol)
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
            IllustrationStage(imageName: "IllustrationCapture", size: 210)
                .padding(.top, BC.Space.sm)

            Text(verbatim: L("stays.empty.title"))
                .font(.title2.bold())
                .foregroundStyle(BC.Color.labelPrimary)

            Text(verbatim: L("stays.empty.body"))
                .font(.subheadline)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: BC.Space.sm) {
                Button(action: onNew) {
                    Label(L("stays.new"), systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())

                Button(action: onCamera) {
                    Label(L("capture.photo"), systemImage: "camera.viewfinder")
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

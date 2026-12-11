import SwiftData
import SwiftUI

struct StaysListView: View {
    @Query(sort: \Stay.checkIn, order: .reverse) private var stays: [Stay]
    @EnvironmentObject private var store: SubscriptionStore
    @State private var showingNewStay = false
    @State private var showingPaywall = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BC.Space.md) {
                    if let banner = latestSealBanner {
                        banner
                    }
                    if stays.isEmpty {
                        EmptyStaysView { startNewStay() }
                    }
                    section("stays.section.now", stays.filter { $0.bucket() == .now })
                    section("stays.section.upcoming", stays.filter { $0.bucket() == .upcoming }.sorted { $0.checkIn < $1.checkIn })
                    section("stays.section.past", stays.filter { $0.bucket() == .past })
                }
                .padding(.horizontal, BC.Space.md)
                .padding(.bottom, BC.Space.xxl)
            }
            .background(BC.Color.bgPrimary)
            .navigationTitle("tab.stays")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { startNewStay() } label: {
                        Label("stays.new", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingNewStay) { NewStaySheet().environmentObject(store) }
            .sheet(isPresented: $showingPaywall) { PaywallView().environmentObject(store) }
            .navigationDestination(for: Stay.self) { StayDetailView(stay: $0) }
        }
    }

    /// Without a plan there is nothing to add a stay to, so the plans come first.
    private func startNewStay() {
        if store.plan == nil { showingPaywall = true } else { showingNewStay = true }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ items: [Stay]) -> some View {
        if !items.isEmpty {
            Text(title)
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
                        Text("\(L("seal.sealed")) · \(L("checklist.checkin")) · \(Formatters.dateTime.string(from: last.capturedAt))")
                            .font(.subheadline.weight(.semibold))
                        Text("\(L("checklist.checkout")) · \(Formatters.date.string(from: stay.checkOut))")
                            .font(.caption)
                            .foregroundStyle(BC.Color.labelSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").foregroundStyle(BC.Color.labelTertiary)
                }
                .padding(BC.Space.md)
                .background(BC.Color.sealedSoft, in: RoundedRectangle(cornerRadius: BC.Radius.md, style: .continuous))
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
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .clipped()
                Label(stay.type.label, systemImage: stay.type.symbol)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .glassCard(radius: 14)
                    .padding(BC.Space.sm)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(stay.name).font(.headline)
                Label(Formatters.dateRange(stay.checkIn, stay.checkOut), systemImage: "calendar")
                    .font(.footnote)
                    .foregroundStyle(BC.Color.labelSecondary)
                HStack(spacing: 6) {
                    if stay.capturedRoomCount(for: .checkIn) > 0 {
                        StatusPill(text: "seal.sealed", systemImage: "checkmark.shield", tone: .sealed)
                    }
                    StatusPill(text: stay.role.label, systemImage: "person", tone: .neutral)
                    StatusPill(verbatim: String(stay.captures.count), systemImage: "photo", tone: .neutral)
                }
            }
            .padding(BC.Space.md)
        }
        .surfaceCard(radius: BC.Radius.lg)
        .clipShape(RoundedRectangle(cornerRadius: BC.Radius.lg, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    @ViewBuilder
    private var cover: some View {
        if let first = stay.captures.filter({ $0.kind == .photo }).min(by: { $0.capturedAt < $1.capturedAt }),
           let image = Thumbnails.image(for: first, maxPixel: 800) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                LinearGradient(colors: [BC.Color.brandSoft, BC.Color.bgGrouped], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: stay.type.symbol)
                    .font(.system(size: 44))
                    .foregroundStyle(BC.Color.brand.opacity(0.6))
            }
        }
    }
}

private struct EmptyStaysView: View {
    var onNew: () -> Void
    var body: some View {
        VStack(spacing: BC.Space.md) {
            Image("IllustrationCapture")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 220)
                .accessibilityHidden(true)
            Text("stays.empty.title").font(.title3.bold())
            Text("stays.empty.body")
                .font(.subheadline)
                .foregroundStyle(BC.Color.labelSecondary)
                .multilineTextAlignment(.center)
            Button(action: onNew) { Label("stays.new", systemImage: "plus") }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(BC.Space.xl)
        .frame(maxWidth: .infinity)
    }
}

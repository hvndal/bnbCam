import SwiftUI

/// Reports made so far. They live in Files › On My iPhone › BeforeCam › Reports too.
struct ReportsView: View {
    @State private var items: [ReportLibrary.Item] = []
    @State private var pendingDelete: ReportLibrary.Item?
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ScrollView {
                        VStack(spacing: BC.Space.md) {
                            IllustrationStage(imageName: "IllustrationReport", size: 210)
                                .padding(.top, BC.Space.xxl)
                            Text(verbatim: L("reports.empty.title"))
                                .font(.title2.bold())
                                .foregroundStyle(BC.Color.labelPrimary)
                            Text(verbatim: L("reports.empty.body"))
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
                        Section {
                            ForEach(items, id: \.url) { item in
                                ReportRow(item: item)
                                    .swipeActions {
                                        Button(role: .destructive) { pendingDelete = item } label: {
                                            Label(L("action.delete"), systemImage: "trash")
                                        }
                                    }
                            }
                        } footer: {
                            Text(verbatim: L("export.savedInFiles"))
                                .padding(.bottom, 84)
                        }
                    }
                }
            }
            .navigationTitle(L("tab.reports"))
            .onAppear {
                reload()
                revealed = true
            }
            .refreshable { reload() }
            .confirmationDialog(L("reports.delete"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                Button(L("action.delete"), role: .destructive) {
                    if let item = pendingDelete { ReportLibrary.delete(item) }
                    pendingDelete = nil
                    Haptics.warning()
                    reload()
                }
            }
        }
    }

    private func reload() {
        items = ReportLibrary.items()
    }
}

private struct ReportRow: View {
    let item: ReportLibrary.Item

    var body: some View {
        HStack(spacing: BC.Space.sm) {
            Image("IllustrationReport")
                .resizable()
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(verbatim: Formatters.dateTime.string(from: item.created))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ShareLink(item: item.zip ?? item.url) {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.borderless)
        }
    }
}

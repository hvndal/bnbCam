import SwiftUI

/// Reports made so far. They live in Files › On My iPhone › BeforeCam › Reports too.
struct ReportsView: View {
    @State private var items: [ReportLibrary.Item] = []
    @State private var pendingDelete: ReportLibrary.Item?

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("reports.empty.title", systemImage: "doc.richtext")
                    } description: {
                        Text("reports.empty.body")
                    }
                } else {
                    List {
                        Section {
                            ForEach(items, id: \.url) { item in
                                ReportRow(item: item)
                                    .swipeActions {
                                        Button(role: .destructive) { pendingDelete = item } label: {
                                            Label("action.delete", systemImage: "trash")
                                        }
                                    }
                            }
                        } footer: {
                            Text("export.savedInFiles")
                        }
                    }
                }
            }
            .navigationTitle("tab.reports")
            .onAppear(perform: reload)
            .refreshable { reload() }
            .confirmationDialog("reports.delete", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                Button("action.delete", role: .destructive) {
                    if let item = pendingDelete { ReportLibrary.delete(item) }
                    pendingDelete = nil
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

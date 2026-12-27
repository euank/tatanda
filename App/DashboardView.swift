import SwiftUI
import Charts
import FoldCore
import UIKit

struct DashboardView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var statistics: Statistics?
    @State private var period: Period = .day
    @State private var page = 0
    @State private var error: String?
    @State private var loading = false
    @State private var needsRefresh = false
    @State private var showSetup = false
    @State private var showRecentEvents = false
    @State private var now = Date()
    @State private var exporting = false
    @State private var exportError: String?
    @State private var exportURL: URL?
    @State private var showExport = false

    private var end: Date {
        Calendar.current.date(byAdding: period.component, value: -page * 30, to: now) ?? now
    }
    private var buckets: [Bucket] { statistics?.buckets(period: period, endingAt: end) ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Fold stats").font(.title2.bold())
                        Text("Recorded by your Shortcuts automations. One close counts as one fold.")
                            .foregroundStyle(.secondary)
                        if let stats = statistics, stats.lifetime == 0 || stats.opens == 0 {
                            Button("Set up automatic counting", systemImage: "bolt.fill") { showSetup = true }
                        }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                        Button("Retry") { Task { await refresh() } }
                    }
                    if let stats = statistics {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
                            metric("Folds today", value: stats.today(at: now))
                            metric("Lifetime folds", value: stats.lifetime)
                            metric("Lifetime opens", value: stats.opens)
                            metric("Average folds per day",
                                   value: stats.averageFoldsPerDay(at: now)
                                    .map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "—",
                                   subtitle: "Excludes today")
                        }
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Fold history").font(.headline)
                            Picker("Group by", selection: $period) {
                                ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.segmented)
                                .onChange(of: period) { _, _ in page = 0 }
                            Chart(buckets) { bucket in
                                BarMark(x: .value("Date", bucket.date, unit: period.component),
                                        y: .value("Folds", bucket.count))
                                    .foregroundStyle(.teal)
                                    .accessibilityLabel(bucket.date.formatted(date: .abbreviated, time: .omitted))
                                    .accessibilityValue("\(bucket.count) folds")
                            }
                            .chartYScale(domain: 0...max(1, buckets.map(\.count).max() ?? 1))
                            .frame(height: 220)
                            HStack {
                                Button("Earlier", systemImage: "chevron.left") { page += 1 }
                                Spacer()
                                Button("Later", systemImage: "chevron.right") { page -= 1 }
                                    .disabled(page == 0)
                            }
                            if let first = buckets.first, let last = buckets.last {
                                Text("\(first.date.formatted(date: .abbreviated, time: .omitted)) – \(last.date.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        DisclosureGroup("Recent events", isExpanded: $showRecentEvents) {
                            VStack(alignment: .leading, spacing: 12) {
                                if stats.recent.isEmpty {
                                    Text("No events yet. Set up both automations, then open and close your iPhone.")
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(Array(stats.recent.reversed().enumerated()), id: \.offset) { _, event in
                                    HStack {
                                        Label(event.state == .closed ? "Closed" : "Opened",
                                              systemImage: event.state == .closed ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                                        Spacer()
                                        Text(event.date.formatted(date: .abbreviated, time: .standard))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Text("Timestamps reflect when the automation action runs. Counts start at setup; disabled or failed automations leave gaps. Pull to refresh after testing an automation.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } else if loading { ProgressView("Reading fold history…") }
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Button("Export all data", systemImage: "square.and.arrow.up") {
                            Task { await exportAllData() }
                        }
                        .disabled(exporting || showExport)
                        if exporting { ProgressView("Preparing export…") }
                    }
                    .font(.subheadline)
                }
                .padding()
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Tatanda")
            .toolbar {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await refresh() } }
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Set up automatic counting", systemImage: "bolt.fill") { showSetup = true }
                }
            }
            .refreshable { await refresh() }
            .task { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
            }
            .onReceive(NotificationCenter.default.publisher(for: .foldRecorded)) { _ in
                // Do not scan history per fold. The user refreshes or reopens the dashboard.
                needsRefresh = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                Task { await refresh() }
            }
            .safeAreaInset(edge: .bottom) {
                if needsRefresh {
                    Button("New events recorded · Refresh") { Task { await refresh() } }
                        .padding().frame(maxWidth: .infinity).background(.regularMaterial)
                }
            }
            .sheet(isPresented: $showSetup) { SetupView() }
            .sheet(isPresented: $showExport, onDismiss: removeExport) {
                if let exportURL { ExportShareSheet(url: exportURL) }
            }
            .alert("Couldn’t export history", isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )) {
                Button("OK", role: .cancel) { exportError = nil }
            } message: {
                Text(exportError ?? "")
            }
        }
    }

    private func metric(_ title: String, value: Int) -> some View {
        metric(title, value: value.formatted())
    }

    private func metric(_ title: String, value: String, subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.largeTitle.bold()).monospacedDigit()
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding()
        .background(.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    @MainActor private func refresh() async {
        guard !loading else { return }
        loading = true
        needsRefresh = false
        defer { loading = false }
        do {
            statistics = try await Storage.store.statistics()
            now = Date()
            error = nil
        } catch {
            self.error = "Couldn’t read fold history: \(error.localizedDescription)"
        }
    }

    @MainActor private func exportAllData() async {
        guard !exporting, !showExport else { return }
        exporting = true
        defer { exporting = false }
        do {
            exportURL = try await Storage.store.exportCSV()
            showExport = true
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func removeExport() {
        if let exportURL { try? FileManager.default.removeItem(at: exportURL) }
        exportURL = nil
    }
}

private struct ExportShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

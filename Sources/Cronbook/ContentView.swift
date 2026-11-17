import SwiftUI

enum SidebarItem: Hashable {
    case overview
    case job(UUID)
}

struct ContentView: View {
    @EnvironmentObject var store: JobStore
    @State private var selection: SidebarItem? = .overview
    @State private var editing: Job?
    @State private var showImport = false

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Label("Overview", systemImage: "square.grid.2x2").tag(SidebarItem.overview)
                Section("Jobs") {
                    ForEach(store.jobs) { job in
                        SidebarRow(job: job, health: store.health[job.id])
                            .tag(SidebarItem.job(job.id))
                            .contextMenu {
                                Button("Run Now") { store.runNow(job) }
                                Button("Edit…") { editing = job }
                                Button(job.enabled ? "Pause" : "Enable") { store.setEnabled(job, !job.enabled) }
                                Divider()
                                Button("Delete", role: .destructive) {
                                    if selection == .job(job.id) { selection = .overview }
                                    store.delete(job)
                                }
                            }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
            .toolbar {
                ToolbarItemGroup {
                    Button { showImport = true } label: { Label("Import", systemImage: "square.and.arrow.down") }
                        .help("Import an existing launchd agent")
                    Button { editing = Job.blank() } label: { Label("New Job", systemImage: "plus") }
                        .help("New job")
                }
            }
        } detail: {
            switch selection {
            case .job(let id):
                if let job = store.jobs.first(where: { $0.id == id }) {
                    JobDetailView(job: job, editing: $editing, onDeleted: { selection = .overview })
                        .id(job.id)
                } else {
                    OverviewView(selection: $selection, editing: $editing)
                }
            default:
                OverviewView(selection: $selection, editing: $editing)
            }
        }
        .sheet(item: $editing) { job in
            JobEditor(job: job) { saved in selection = .job(saved.id) }
                .environmentObject(store)
        }
        .sheet(isPresented: $showImport) {
            ImportSheet().environmentObject(store)
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}

struct SidebarRow: View {
    let job: Job
    let health: JobHealth?
    var body: some View {
        let state = health?.state ?? .neverRun
        HStack(spacing: 8) {
            Image(systemName: state.icon).foregroundStyle(state.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(job.name.isEmpty ? "Untitled" : job.name).lineLimit(1)
                Text(job.schedule.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - Overview

struct OverviewView: View {
    @EnvironmentObject var store: JobStore
    @Binding var selection: SidebarItem?
    @Binding var editing: Job?

    private func count(_ s: HealthState) -> Int {
        store.jobs.filter { (store.health[$0.id]?.state ?? .neverRun) == s }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Overview").font(.largeTitle.bold())
                    Spacer()
                    Button { store.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                }

                HStack(spacing: 12) {
                    StatTile(title: "Jobs", value: "\(store.jobs.count)")
                    StatTile(title: "Healthy", value: "\(count(.healthy) + count(.running))", tint: .green)
                    StatTile(title: "Failing", value: "\(count(.failing))", tint: count(.failing) > 0 ? .red : .primary)
                    StatTile(title: "Needs attention", value: "\(count(.late) + count(.notLoaded))", tint: count(.late) + count(.notLoaded) > 0 ? .orange : .primary)
                    StatTile(title: "Paused", value: "\(count(.disabled))")
                }

                if store.jobs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "calendar.badge.clock").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text("No jobs yet").font(.title3.weight(.semibold))
                        Text("Create a Bash or Python job, or import an existing launchd agent.")
                            .foregroundStyle(.secondary)
                        Button("New Job") { editing = Job.blank() }.buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], spacing: 14) {
                        ForEach(store.jobs) { job in
                            JobCard(job: job, health: store.health[job.id] ?? JobHealth())
                                .onTapGesture { selection = .job(job.id) }
                        }
                    }
                }
            }
            .padding(24)
        }
    }
}

struct JobCard: View {
    let job: Job
    let health: JobHealth
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: job.kind.icon).foregroundStyle(.secondary)
                Text(job.name.isEmpty ? "Untitled" : job.name).font(.headline).lineLimit(1)
                Spacer()
                StatusBadge(state: health.state)
            }
            Text(job.schedule.summary).font(.subheadline).foregroundStyle(.secondary)
            RunStrip(runs: health.recent)
            HStack {
                Text("Last run \(health.last.map { relative($0.startDate) } ?? "—")")
                Spacer()
                if let next = health.nextRun, job.enabled { Text("Next \(relative(next))") }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(health.state.color.opacity(0.35), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Import

struct ImportSheet: View {
    @EnvironmentObject var store: JobStore
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [ImportCandidate] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import existing launch agents").font(.title2.bold())
            Text("Scheduled agents in ~/Library/LaunchAgents can be converted into Cronbook jobs. The original plist is moved to the Trash.")
                .foregroundStyle(.secondary)
            if candidates.isEmpty {
                Text("No importable agents found.").foregroundStyle(.secondary).padding(.vertical, 20)
            } else {
                List(candidates) { c in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.label).font(.headline)
                            Text(c.schedule.summary).font(.caption).foregroundStyle(.secondary)
                            Text(c.command).font(.system(.caption, design: .monospaced)).lineLimit(2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Import") {
                            store.importAgent(c)
                            candidates = store.importCandidates()
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(minHeight: 200)
            }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20)
        .frame(width: 560, height: 420)
        .onAppear { candidates = store.importCandidates() }
    }
}

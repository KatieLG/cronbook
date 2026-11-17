import SwiftUI
import AppKit

struct JobDetailView: View {
    @EnvironmentObject var store: JobStore
    let job: Job
    @Binding var editing: Job?
    var onDeleted: () -> Void

    @State private var confirmDelete = false
    @State private var logText = ""

    private var health: JobHealth { store.health[job.id] ?? JobHealth() }
    private var isRunning: Bool { store.runningNow.contains(job.id) || health.state == .running }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !health.detail.isEmpty {
                    Text(health.detail).foregroundStyle(health.state.color)
                }
                stats
                runs
                scriptSection
                logSection
            }
            .padding(24)
        }
        .confirmationDialog("Delete “\(job.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Job", role: .destructive) {
                store.delete(job)
                onDeleted()
            }
        } message: {
            Text("This unschedules the job and removes its script, history and logs.")
        }
        .task(id: job.id) {
            while !Task.isCancelled {
                logText = store.readLog(job)
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(job.name.isEmpty ? "Untitled" : job.name).font(.largeTitle.bold())
                StatusBadge(state: health.state)
                Spacer()
            }
            if !job.notes.isEmpty { Text(job.notes).foregroundStyle(.secondary) }
            HStack(spacing: 10) {
                Button { store.runNow(job) } label: {
                    Label(isRunning ? "Running…" : "Run Now", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning)

                Button { editing = job } label: { Label("Edit", systemImage: "pencil") }

                Button { store.setEnabled(job, !job.enabled) } label: {
                    Label(job.enabled ? "Pause" : "Enable", systemImage: job.enabled ? "pause.fill" : "play.circle")
                }

                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                Spacer()
            }
        }
    }

    private var stats: some View {
        HStack(spacing: 12) {
            StatTile(title: "Schedule", value: job.schedule.summary)
            StatTile(title: "Last run", value: health.last.map { relative($0.startDate) } ?? "—",
                     tint: health.last.map { $0.succeeded ? .primary : .red } ?? .primary)
            StatTile(title: "Next run", value: job.enabled ? (health.nextRun.map { relative($0) } ?? "—") : "Paused")
            StatTile(title: "Success (last \(health.recent.count))",
                     value: health.successRate.map { "\(Int($0 * 100))%" } ?? "—",
                     tint: (health.successRate ?? 1) < 1 ? .orange : .primary)
            StatTile(title: "Last duration", value: health.last.map { durationString($0.duration) } ?? "—")
        }
    }

    private var runs: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent runs").font(.headline)
            RunStrip(runs: health.recent)
            if let last = health.last {
                Text("Last: \(last.startDate.formatted(date: .abbreviated, time: .standard)) · exit \(last.exit) · \(durationString(last.duration))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var scriptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(job.kind.label) script").font(.headline)
                if job.useFile { Text(job.filePath).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Reveal Script") { NSWorkspace.shared.activateFileViewerSelecting([job.scriptURL]) }
                    .buttonStyle(.link)
            }
            let content = job.useFile
                ? ((try? String(contentsOf: job.scriptURL, encoding: .utf8)) ?? "Couldn't read \(job.filePath)")
                : job.body
            Text(content)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Log").font(.headline)
                Spacer()
                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([job.logURL]) }.buttonStyle(.link)
                Button("Clear") { store.clearLog(job); logText = "" }.buttonStyle(.link)
            }
            ScrollView {
                Text(logText.isEmpty ? "No output yet." : logText)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(logText.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: 260)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

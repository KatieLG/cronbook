import Foundation
import AppKit

struct ImportCandidate: Identifiable {
    var id: String { label }
    let label: String
    let url: URL
    let command: String
    let schedule: Schedule
}

@MainActor
final class JobStore: ObservableObject {
    @Published var jobs: [Job] = []
    @Published var health: [UUID: JobHealth] = [:]
    @Published var runningNow: Set<UUID> = []
    @Published var errorMessage: String?

    private var timer: Timer?

    init() {
        try? Paths.ensureDirs()
        load()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Loading

    func load() {
        let decoder = JSONDecoder()
        let files = (try? FileManager.default.contentsOfDirectory(at: Paths.jobs, includingPropertiesForKeys: nil)) ?? []
        jobs = files.filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(Job.self, from: Data(contentsOf: $0)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Health

    func refresh() {
        let snapshot = jobs
        Task.detached(priority: .utility) {
            var result: [UUID: JobHealth] = [:]
            for job in snapshot { result[job.id] = JobStore.computeHealth(job) }
            await MainActor.run { [result] in self.health = result }
        }
    }

    nonisolated static func computeHealth(_ job: Job, now: Date = Date()) -> JobHealth {
        let runs = History.read(job)
        var h = JobHealth()
        h.last = runs.last
        h.recent = Array(runs.suffix(20))
        if !h.recent.isEmpty {
            h.successRate = Double(h.recent.filter(\.succeeded).count) / Double(h.recent.count)
        }
        let status = Launchd.status(label: job.label)

        if !job.enabled {
            h.state = .disabled
            h.detail = "Paused — not scheduled in launchd."
            return h
        }
        h.nextRun = job.schedule.nextRun(after: runs.last?.startDate, now: now)
        if status.running {
            h.state = .running
            h.detail = "Running now" + (status.pid.map { " (pid \($0))" } ?? "")
        } else if !status.loaded {
            h.state = .notLoaded
            h.detail = "The launchd agent isn't loaded. Open the job and press Save to reload it."
        } else if let last = runs.last {
            if !last.succeeded {
                h.state = .failing
                h.detail = "Last run exited with code \(last.exit). Check the log below."
            } else if job.schedule.kind == .interval,
                      now.timeIntervalSince(last.startDate) > Double(job.schedule.intervalSeconds) * 2 + 60 {
                h.state = .late
                h.detail = "No run for a while — the laptop may have been asleep."
            } else {
                h.state = .healthy
                h.detail = "Last run succeeded."
            }
        } else {
            h.state = .neverRun
            h.detail = "Scheduled, but hasn't run yet."
        }
        return h
    }

    // MARK: Save / delete

    func save(_ job: Job) throws {
        try Paths.ensureDirs()
        var job = job
        job.name = job.name.trimmingCharacters(in: .whitespacesAndNewlines)

        let plain = JSONEncoder()
        plain.outputFormatting = [.prettyPrinted, .sortedKeys]
        try plain.encode(job).write(to: job.jsonURL, options: .atomic)

        if !job.useFile {
            try job.body.write(to: job.inlineScriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: job.inlineScriptURL.path)
        }
        try Generator.runnerScript(for: job).write(to: job.runnerURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: job.runnerURL.path)

        try apply(job)

        if let i = jobs.firstIndex(where: { $0.id == job.id }) { jobs[i] = job } else { jobs.append(job) }
        jobs.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        refresh()
    }

    private func apply(_ job: Job) throws {
        Launchd.bootout(label: job.label)
        if job.enabled {
            try Generator.plist(for: job).write(to: job.plistURL, options: .atomic)
            try Launchd.bootstrap(plist: job.plistURL)
        } else {
            try? FileManager.default.removeItem(at: job.plistURL)
        }
    }

    func setEnabled(_ job: Job, _ enabled: Bool) {
        var j = job
        j.enabled = enabled
        do { try save(j) } catch { errorMessage = error.localizedDescription }
    }

    func delete(_ job: Job) {
        Launchd.bootout(label: job.label)
        let fm = FileManager.default
        for url in [job.plistURL, job.jsonURL, job.runnerURL, job.logURL, job.launchdLogURL, job.historyURL, job.inlineScriptURL] {
            try? fm.removeItem(at: url)
        }
        jobs.removeAll { $0.id == job.id }
        health[job.id] = nil
    }

    // MARK: Run now

    func runNow(_ job: Job) {
        guard !runningNow.contains(job.id) else { return }
        // Refresh the runner so edits are always picked up.
        try? Generator.runnerScript(for: job).write(to: job.runnerURL, atomically: true, encoding: .utf8)
        runningNow.insert(job.id)
        let runner = job.runnerURL.path
        let id = job.id
        Task.detached {
            Launchd.shell("/bin/bash", [runner])
            await MainActor.run {
                self.runningNow.remove(id)
                self.refresh()
            }
        }
    }

    // MARK: Logs

    func readLog(_ job: Job, maxBytes: Int = 40_000) -> String {
        var text = ""
        if let handle = try? FileHandle(forReadingFrom: job.logURL) {
            defer { try? handle.close() }
            if let size = try? handle.seekToEnd() {
                let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
                try? handle.seek(toOffset: start)
                if let data = try? handle.readToEnd() { text = String(decoding: data, as: UTF8.self) }
            }
        }
        if let extra = try? String(contentsOf: job.launchdLogURL, encoding: .utf8),
           !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text += "\n--- launchd messages ---\n" + extra.suffix(4000)
        }
        return text
    }

    func clearLog(_ job: Job) {
        try? "".write(to: job.logURL, atomically: true, encoding: .utf8)
        try? "".write(to: job.launchdLogURL, atomically: true, encoding: .utf8)
        try? FileManager.default.removeItem(at: job.historyURL)
        refresh()
    }

    // MARK: Import existing launch agents

    func importCandidates() -> [ImportCandidate] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: Paths.agents, includingPropertiesForKeys: nil)) ?? []
        var out: [ImportCandidate] = []
        for url in urls where url.pathExtension == "plist" {
            guard let data = try? Data(contentsOf: url),
                  let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let label = dict["Label"] as? String,
                  !label.hasPrefix(Paths.labelPrefix),
                  let args = dict["ProgramArguments"] as? [String], !args.isEmpty
            else { continue }

            var schedule = Schedule()
            if let secs = dict["StartInterval"] as? Int {
                schedule.kind = .interval
                if secs % 86400 == 0 { schedule.intervalUnit = .days; schedule.intervalValue = secs / 86400 }
                else if secs % 3600 == 0 { schedule.intervalUnit = .hours; schedule.intervalValue = secs / 3600 }
                else if secs % 60 == 0 { schedule.intervalUnit = .minutes; schedule.intervalValue = secs / 60 }
                else { schedule.intervalUnit = .seconds; schedule.intervalValue = secs }
            } else if let cal = (dict["StartCalendarInterval"] as? [[String: Int]]) ?? (dict["StartCalendarInterval"] as? [String: Int]).map({ [$0] }),
                      let first = cal.first,
                      cal.allSatisfy({ $0["Day"] == nil && $0["Month"] == nil }) {
                schedule.kind = .calendar
                schedule.hour = first["Hour"] ?? 0
                schedule.minute = first["Minute"] ?? 0
                let days = cal.compactMap { $0["Weekday"] }.map { $0 % 7 }
                schedule.weekdays = days.isEmpty ? Set(0...6) : Set(days)
            } else {
                continue
            }

            let command: String
            if args.count == 3, ["sh", "bash", "zsh", "/bin/sh", "/bin/bash", "/bin/zsh"].contains(args[0]), args[1] == "-c" {
                command = args[2]
            } else {
                command = args.map { Generator.shq($0) }.joined(separator: " ")
            }
            out.append(ImportCandidate(label: label, url: url, command: command, schedule: schedule))
        }
        return out.sorted { $0.label < $1.label }
    }

    /// Converts an existing launch agent into a Cronbook job. The original plist is moved to the Trash.
    func importAgent(_ c: ImportCandidate) {
        var job = Job.blank()
        job.name = c.label
        job.notes = "Imported from \(c.url.lastPathComponent)"
        job.body = "#!/bin/bash\n\(c.command)\n"
        job.schedule = c.schedule
        do {
            Launchd.bootout(label: c.label)
            try FileManager.default.trashItem(at: c.url, resultingItemURL: nil)
            try save(job)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

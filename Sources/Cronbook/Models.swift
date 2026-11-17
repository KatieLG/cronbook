import Foundation

// MARK: - Paths

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let support = home.appendingPathComponent("Library/Application Support/Cronbook")
    static let jobs = support.appendingPathComponent("jobs")
    static let scripts = support.appendingPathComponent("scripts")
    static let history = support.appendingPathComponent("history")
    static let logs = home.appendingPathComponent("Library/Logs/Cronbook")
    static let agents = home.appendingPathComponent("Library/LaunchAgents")
    static let labelPrefix = "com.cronbook."

    static func ensureDirs() throws {
        for url in [jobs, scripts, history, logs, agents] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}

// MARK: - Job

enum ScriptKind: String, Codable, CaseIterable, Identifiable {
    case bash, python
    var id: String { rawValue }
    var label: String { self == .bash ? "Bash" : "Python" }
    var fileExtension: String { self == .bash ? "sh" : "py" }
    var icon: String { self == .bash ? "terminal" : "chevron.left.forwardslash.chevron.right" }
}

enum ScheduleKind: String, Codable, CaseIterable, Identifiable {
    case interval, calendar
    var id: String { rawValue }
    var label: String { self == .interval ? "Repeat every…" : "At a set time" }
}

enum IntervalUnit: String, Codable, CaseIterable, Identifiable {
    case seconds, minutes, hours, days
    var id: String { rawValue }
    var multiplier: Int {
        switch self {
        case .seconds: return 1
        case .minutes: return 60
        case .hours: return 3600
        case .days: return 86400
        }
    }
}

struct Schedule: Codable, Equatable {
    var kind: ScheduleKind = .interval
    var intervalValue: Int = 10
    var intervalUnit: IntervalUnit = .minutes
    var hour: Int = 9
    var minute: Int = 0
    /// 0 = Sunday … 6 = Saturday (launchd convention)
    var weekdays: Set<Int> = [0, 1, 2, 3, 4, 5, 6]

    var intervalSeconds: Int { max(1, intervalValue) * intervalUnit.multiplier }

    static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    var summary: String {
        switch kind {
        case .interval:
            let unit = intervalValue == 1 ? String(intervalUnit.rawValue.dropLast()) : intervalUnit.rawValue
            return "Every \(intervalValue == 1 ? "" : "\(intervalValue) ")\(unit)"
        case .calendar:
            let time = String(format: "%02d:%02d", hour, minute)
            if weekdays.count == 7 || weekdays.isEmpty { return "Daily at \(time)" }
            if weekdays == [1, 2, 3, 4, 5] { return "Weekdays at \(time)" }
            if weekdays == [0, 6] { return "Weekends at \(time)" }
            let names = weekdays.sorted().map { Schedule.dayNames[$0] }.joined(separator: ", ")
            return "\(names) at \(time)"
        }
    }

    /// Best-effort next fire time given the last run (used for display only).
    func nextRun(after last: Date?, now: Date = Date()) -> Date? {
        switch kind {
        case .interval:
            guard let last else { return nil }
            var next = last.addingTimeInterval(TimeInterval(intervalSeconds))
            if next < now { next = now }
            return next
        case .calendar:
            let cal = Calendar.current
            let days = weekdays.isEmpty ? Set(0...6) : weekdays
            for offset in 0...7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: now),
                      let candidate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)
                else { continue }
                let weekday = cal.component(.weekday, from: candidate) - 1
                if candidate > now && days.contains(weekday) { return candidate }
            }
            return nil
        }
    }
}

struct Job: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var notes = ""
    var kind: ScriptKind = .bash
    var useFile = false
    var body = ""
    var filePath = ""
    var schedule = Schedule()
    var runAtLoad = false
    var enabled = true
    var workingDirectory = ""
    /// KEY=VALUE per line
    var environment = ""
    var createdAt = Date()

    var label: String { Paths.labelPrefix + id.uuidString.lowercased() }
    var logURL: URL { Paths.logs.appendingPathComponent("\(id.uuidString.lowercased()).log") }
    var launchdLogURL: URL { Paths.logs.appendingPathComponent("\(id.uuidString.lowercased()).launchd.log") }
    var historyURL: URL { Paths.history.appendingPathComponent("\(id.uuidString.lowercased()).jsonl") }
    var jsonURL: URL { Paths.jobs.appendingPathComponent("\(id.uuidString.lowercased()).json") }
    var runnerURL: URL { Paths.scripts.appendingPathComponent("\(id.uuidString.lowercased()).run.sh") }
    var plistURL: URL { Paths.agents.appendingPathComponent("\(label).plist") }
    var inlineScriptURL: URL {
        Paths.scripts.appendingPathComponent("\(id.uuidString.lowercased()).\(kind.fileExtension)")
    }
    var scriptURL: URL {
        useFile ? URL(fileURLWithPath: (filePath as NSString).expandingTildeInPath) : inlineScriptURL
    }

    static func template(kind: ScriptKind) -> String {
        switch kind {
        case .bash:
            return "#!/bin/bash\n# Runs on schedule. Output goes to the job log.\ncurl -fsS https://example.com/ > /dev/null\necho \"ok\"\n"
        case .python:
            return "import urllib.request\n\n# Runs on schedule. Output goes to the job log.\nwith urllib.request.urlopen(\"https://example.com/\") as r:\n    print(r.status)\n"
        }
    }

    static func blank() -> Job {
        var j = Job()
        j.body = template(kind: .bash)
        return j
    }
}

// MARK: - History & health

struct RunRecord: Codable, Identifiable, Equatable {
    var start: Double
    var end: Double
    var exit: Int
    var id: Double { start }
    var startDate: Date { Date(timeIntervalSince1970: start) }
    var duration: TimeInterval { max(0, end - start) }
    var succeeded: Bool { exit == 0 }
}

enum HealthState {
    case healthy, failing, running, neverRun, late, disabled, notLoaded

    var label: String {
        switch self {
        case .healthy: return "Healthy"
        case .failing: return "Failing"
        case .running: return "Running"
        case .neverRun: return "Not run yet"
        case .late: return "Late"
        case .disabled: return "Disabled"
        case .notLoaded: return "Not loaded"
        }
    }
}

struct JobHealth {
    var state: HealthState = .neverRun
    var last: RunRecord?
    var recent: [RunRecord] = []
    var successRate: Double?
    var nextRun: Date?
    var detail: String = ""
}

enum History {
    static func read(_ job: Job, limit: Int = 200) -> [RunRecord] {
        guard let text = try? String(contentsOf: job.historyURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        return text.split(separator: "\n").suffix(limit).compactMap {
            try? decoder.decode(RunRecord.self, from: Data($0.utf8))
        }
    }
}

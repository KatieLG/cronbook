import SwiftUI
import AppKit

struct JobEditor: View {
    @EnvironmentObject var store: JobStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Job
    private let isNew: Bool
    private let onSaved: (Job) -> Void
    @State private var error: String?

    init(job: Job, onSaved: @escaping (Job) -> Void) {
        _draft = State(initialValue: job)
        isNew = job.name.isEmpty && job.createdAt.timeIntervalSinceNow > -5
        self.onSaved = onSaved
    }

    private var timeBinding: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: draft.schedule.hour, minute: draft.schedule.minute, second: 0, of: Date()) ?? Date()
        } set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            draft.schedule.hour = c.hour ?? 0
            draft.schedule.minute = c.minute ?? 0
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("General") {
                    TextField("Name", text: $draft.name, prompt: Text("e.g. Wake planning poker"))
                    TextField("Notes", text: $draft.notes, prompt: Text("Optional"))
                    Toggle("Enabled", isOn: $draft.enabled)
                }

                Section("Script") {
                    Picker("Language", selection: $draft.kind) {
                        ForEach(ScriptKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: draft.kind) { old, new in
                        // Swap the starter template if the user hasn't edited it.
                        if draft.body == Job.template(kind: old) { draft.body = Job.template(kind: new) }
                    }

                    Picker("Source", selection: $draft.useFile) {
                        Text("Inline").tag(false)
                        Text("File on disk").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if draft.useFile {
                        HStack {
                            TextField("Path", text: $draft.filePath, prompt: Text("~/scripts/my_job.\(draft.kind.fileExtension)"))
                            Button("Choose…") { chooseFile() }
                        }
                    } else {
                        CodeEditor(text: $draft.body).frame(height: 180)
                    }
                }

                Section("Schedule") {
                    Picker("Run", selection: $draft.schedule.kind) {
                        ForEach(ScheduleKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if draft.schedule.kind == .interval {
                        HStack {
                            Stepper(value: $draft.schedule.intervalValue, in: 1...9999) {
                                Text("Every \(draft.schedule.intervalValue)")
                            }
                            Picker("", selection: $draft.schedule.intervalUnit) {
                                ForEach(IntervalUnit.allCases) { Text($0.rawValue.capitalized).tag($0) }
                            }
                            .labelsHidden().frame(width: 110)
                        }
                    } else {
                        DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                        HStack {
                            ForEach(0..<7, id: \.self) { d in
                                Toggle(Schedule.dayNames[d], isOn: Binding(
                                    get: { draft.schedule.weekdays.contains(d) },
                                    set: { on in
                                        if on { draft.schedule.weekdays.insert(d) } else { draft.schedule.weekdays.remove(d) }
                                    }))
                                .toggleStyle(.button)
                            }
                        }
                    }
                    Toggle("Also run when scheduled / at login", isOn: $draft.runAtLoad)
                    Text(draft.schedule.summary).font(.caption).foregroundStyle(.secondary)
                }

                Section("Advanced") {
                    TextField("Working directory", text: $draft.workingDirectory, prompt: Text("Defaults to home"))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Environment variables (KEY=VALUE per line)").font(.caption).foregroundStyle(.secondary)
                        TextEditor(text: $draft.environment)
                            .font(.system(.caption, design: .monospaced))
                            .frame(height: 60)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                if let error { Text(error).foregroundStyle(.red).font(.caption).lineLimit(2) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Create" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 600, height: 720)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { draft.filePath = url.path }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { error = "Give the job a name."; return }
        if draft.useFile {
            let path = (draft.filePath as NSString).expandingTildeInPath
            if !FileManager.default.fileExists(atPath: path) { error = "Script file not found: \(draft.filePath)"; return }
        } else if draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            error = "The script is empty."; return
        }
        if draft.schedule.kind == .interval && draft.schedule.intervalSeconds < 10 {
            error = "Intervals under 10 seconds aren't supported."; return
        }
        do {
            try store.save(draft)
            onSaved(draft)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

import SwiftUI
import AppKit

extension HealthState {
    var color: Color {
        switch self {
        case .healthy: return .green
        case .failing: return .red
        case .running: return .blue
        case .late: return .orange
        case .neverRun, .disabled, .notLoaded: return .gray
        }
    }
    var icon: String {
        switch self {
        case .healthy: return "checkmark.circle.fill"
        case .failing: return "xmark.octagon.fill"
        case .running: return "arrow.triangle.2.circlepath.circle.fill"
        case .late: return "clock.badge.exclamationmark.fill"
        case .neverRun: return "circle.dashed"
        case .disabled: return "pause.circle.fill"
        case .notLoaded: return "exclamationmark.triangle.fill"
        }
    }
}

func relative(_ date: Date?) -> String {
    guard let date else { return "—" }
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .full
    return f.localizedString(for: date, relativeTo: Date())
}

func durationString(_ t: TimeInterval) -> String {
    if t < 1 { return "<1s" }
    if t < 60 { return "\(Int(t))s" }
    return "\(Int(t / 60))m \(Int(t) % 60)s"
}

struct StatusBadge: View {
    let state: HealthState
    var body: some View {
        Label(state.label, systemImage: state.icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(state.color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(state.color.opacity(0.15), in: Capsule())
    }
}

struct RunStrip: View {
    let runs: [RunRecord]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(runs) { r in
                RoundedRectangle(cornerRadius: 2)
                    .fill(r.succeeded ? Color.green : Color.red)
                    .frame(width: 8, height: 18)
                    .help("\(r.startDate.formatted(date: .abbreviated, time: .standard)) — exit \(r.exit), \(durationString(r.duration))")
            }
            if runs.isEmpty {
                Text("No runs recorded").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var tint: Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// A plain-text editor with smart quotes/dashes disabled so scripts aren't mangled.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let tv = scroll.documentView as! NSTextView
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.isRichText = false
        tv.allowsUndo = true
        tv.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.delegate = context.coordinator
        tv.string = text
        scroll.borderType = .bezelBorder
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        let tv = nsView.documentView as! NSTextView
        if tv.string != text { tv.string = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        init(_ parent: CodeEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}

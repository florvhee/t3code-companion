import SwiftUI

// Changing privacy mode invalidates every older read, including one already in flight.
final class ActivityModel: ObservableObject {
    @Published private(set) var report: ActivityReport?
    @Published private(set) var showTitles = false
    private(set) var revision = 0
    @Published private(set) var now = Date()
    private var lastRead: Date?
    private var seenThrough: Date

    init(seenThrough: Date = Date()) {
        self.seenThrough = seenThrough
    }

    // Only advance to the last successful snapshot, never the wall clock at dismissal.
    func endVisit() -> Date? {
        guard let lastRead, lastRead > seenThrough else { return nil }
        seenThrough = lastRead
        return lastRead
    }

    func isNew(_ row: ActivityReport.Row) -> Bool {
        guard row.item.state == .finished || row.item.state == .failed, let date = row.item.date else { return false }
        return date > seenThrough
    }

    func age(_ date: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes == 0 { return "< 1 min" }
        if minutes < 60 { return "\(minutes) min" }
        let rest = minutes % 60
        return "\(minutes / 60) h" + (rest == 0 ? "" : " \(rest) min")
    }

    func setTitles(_ visible: Bool) {
        revision += 1
        report = nil
        showTitles = visible
    }

    @discardableResult
    func accept(_ result: ActivityReport, revision: Int, readAt: Date = Date()) -> Bool {
        guard revision == self.revision else { return false }
        lastRead = result.available.contains("Mac") ? readAt : nil
        if report != result || abs(readAt.timeIntervalSince(now)) >= 15 { now = readAt }
        if report != result { report = result }
        return true
    }
}

private extension ActivityState {
    var symbol: String {
        switch self {
        case .input: return "hand.raised.fill"
        case .working: return "gearshape.fill"
        case .waiting: return "clock"
        case .failed: return "exclamationmark.triangle.fill"
        case .finished: return "checkmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .input: return .orange
        case .working: return .indigo
        case .waiting: return .secondary
        case .failed: return .red
        case .finished: return Color(nsColor: .systemTeal)
        }
    }
}

extension T3Destination {
    func open(completion: @escaping (Bool) -> Void) {
        let workspace = NSWorkspace.shared
        let bundleID = "com.t3tools.t3code"
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let finished: (NSRunningApplication?, Error?) -> Void = { app, error in
            let opened = app != nil && error == nil
            DispatchQueue.main.async { completion(opened) }
        }
        switch self {
        case .application:
            guard let app = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
                completion(false)
                return
            }
            workspace.openApplication(at: app, configuration: config, completionHandler: finished)
        case .thread(let link):
            guard link.scheme == "t3code", link.host == "threads",
                  let app = workspace.urlForApplication(toOpen: link),
                  Bundle(url: app)?.bundleIdentifier == bundleID else {
                completion(false)
                return
            }
            workspace.open([link], withApplicationAt: app, configuration: config, completionHandler: finished)
        }
    }
}

struct ActivityPanel: View {
    @ObservedObject var model: ActivityModel
    let toggleTitles: () -> Void
    let close: () -> Void
    @State private var openError = false

    private func openThread(_ link: URL) {
        let revision = model.revision
        T3Destination.thread(link).open { opened in
            guard revision == model.revision else { return }
            if opened { close() } else { openError = true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Activité").font(.title3.bold())
                Spacer()
                Button(action: toggleTitles) {
                    Label(model.showTitles ? "Masquer les titres" : "Afficher les titres",
                          systemImage: model.showTitles ? "eye.slash" : "eye")
                }
                .controlSize(.small)
                Button(action: close) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Fermer")
            }
            Divider()
            if let report = model.report {
                if !report.unavailable.isEmpty {
                    Label("Indisponible · " + report.unavailable.joined(separator: ", "), systemImage: "wifi.slash")
                        .foregroundStyle(.secondary)
                }
                if !report.available.isEmpty {
                    if model.showTitles {
                        if report.rows.isEmpty {
                            Text("Aucune activité récente").foregroundStyle(.secondary)
                        } else {
                            ScrollView {
                                groups(report)
                                    .padding(.trailing, 6)
                            }
                            .frame(height: min(335, CGFloat(report.rows.count * 60 + groupsCount(report) * 39)))
                        }
                    } else {
                        groups(report)
                    }
                    Divider()
                    Text(report.available.joined(separator: " · ") +
                         (model.showTitles ? "   ·   Titres masqués à la fermeture" : "   ·   Titres masqués"))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Pico réessaie automatiquement.").foregroundStyle(.secondary)
                }
            } else {
                Text("Lecture de l’activité…").foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 336, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .alert("Impossible d’ouvrir ce fil dans T3 Code.", isPresented: $openError) {
            Button("OK") {}
        }
    }

    private func groupsCount(_ report: ActivityReport) -> Int {
        Set(report.rows.map { $0.item.state }).count
    }

    private func groups(_ report: ActivityReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(ActivityState.allCases, id: \.self) { state in
                let rows = report.rows.filter { $0.item.state == state }
                if !rows.isEmpty || (!model.showTitles && state != .failed) {
                    HStack(spacing: 9) {
                        Image(systemName: state.symbol).foregroundStyle(state.tint).frame(width: 18)
                        Text(state.label).fontWeight(.medium)
                        if !model.showTitles {
                            let agents = rows.reduce(0) { $0 + $1.item.agents }
                            let fresh = rows.filter(model.isNew).count
                            VStack(alignment: .leading, spacing: 2) {
                                if state == .input, let oldest = rows.compactMap({ $0.item.date }).min() {
                                    Text("depuis " + model.age(oldest))
                                }
                                if agents > 0 { Text(Activity.agentLabel(agents)) }
                                if fresh > 0 {
                                    Text(fresh == 1 ? "1 nouveau" : "\(fresh) nouveaux")
                                        .fontWeight(.medium).foregroundStyle(state.tint)
                                }
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(String(rows.count)).monospacedDigit().fontWeight(.semibold)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(state.tint.opacity(0.13), in: Capsule())
                    }
                    if model.showTitles {
                        ForEach(rows.indices, id: \.self) { index in
                            let row = rows[index]
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    let title = row.item.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                                    Text(verbatim: title.isEmpty ? "Sans titre" : title)
                                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    HStack(spacing: 4) {
                                        Text(row.source + " · " + row.item.kind.rawValue)
                                        if let date = row.item.date {
                                            Text("·")
                                            if state == .input {
                                                Text("depuis " + model.age(date))
                                            } else {
                                                Text(date, style: .time)
                                            }
                                        }
                                        if model.isNew(row) {
                                            Text("· Nouveau").fontWeight(.semibold).foregroundStyle(state.tint)
                                        }
                                        if row.item.agents > 0 && state != .input {
                                            Text("·")
                                            Text(Activity.agentLabel(row.item.agents))
                                        }
                                    }
                                    .font(.caption).foregroundStyle(.secondary)
                                    if state == .input && row.item.agents > 0 {
                                        Text(Activity.agentLabel(row.item.agents)).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 3)
                                if let link = row.item.threadLink {
                                    Button { openThread(link) } label: {
                                        Image(systemName: "arrow.up.right").frame(width: 20, height: 20)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Ouvrir dans T3 Code")
                                    .accessibilityLabel("Ouvrir ce fil dans T3 Code")
                                }
                            }
                            .padding(.leading, 27)
                        }
                    }
                }
            }
        }
    }
}

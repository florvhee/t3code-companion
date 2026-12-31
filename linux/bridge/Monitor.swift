import Foundation

// Only summary counts cross the pipe unless the panel explicitly requests titles.
struct Poll: Decodable {
    var titles = false
    var available = false
    var seen: Double = 0
    var demo: Int?
}

struct Snapshot: Encodable {
    struct Group: Encodable {
        let label: String
        let count: Int
        let detail: String
        let items: [Item]
    }
    struct Item: Encodable {
        let title: String
        let detail: String
        let link: String?
    }
    let mood: String
    let label: String
    let count: Int
    let nightcap: Bool
    let gesture: String?
    let readAt: Double?
    let groups: [Group]
    let sources: [String]
    let unavailable: [String]
}

struct Monitor {
    var local = LocalStatus()
    var linked = LinkedMachines()
    private var reactions = Reactions()
    private var moments = LifeMoments()
    private var demoing = false
    private let start = ProcessInfo.processInfo.systemUptime

    mutating func snapshot(_ poll: Poll) -> Snapshot {
        let demo = poll.demo.map { DemoSource.sequence[max(0, $0) % DemoSource.sequence.count] }
        if demoing != (demo != nil) {
            reactions = Reactions()
            moments.enterDemo()
            demoing.toggle()
        }
        let date = Date()
        let sources: [ActivitySource]
        if let demo { sources = [DemoSource(mood: demo.0)] } else { sources = [local] + linked.sources(now: date) }
        let report = ActivityReport(sources: sources, showTitles: poll.titles, now: date)
        let model = ActivityModel(seenThrough: Date(timeIntervalSince1970: poll.seen))
        model.accept(report, revision: 0, readAt: date)
        let now = ProcessInfo.processInfo.systemUptime
        let activity = report.activity
        let count = activity?.inputCount ?? 0
        let mood = demo?.0 ?? reactions.update(activity, now: now)
        let hour = Calendar.current.component(.hour, from: date)
        let nightcap = demoing ? demo?.1 == .yawn : LifeMoments.nightcap(hour: hour, mood: mood)
        let gesture = demoing ? demo?.1 : moments.due(after: now - start, mood: mood,
            working: activity?.isWorking == true, available: poll.available, hour: hour)
        let label = count == 0 ? mood.label : count == 1 ? "1 réponse attendue" : "\(count) réponses attendues"
        let groups = ActivityState.allCases.map { state -> Snapshot.Group in
            let rows = report.rows.filter { $0.item.state == state }
            let agents = rows.reduce(0) { $0 + $1.item.agents }
            let fresh = rows.filter(model.isNew).count
            var details: [String] = []
            if state == .input, let oldest = rows.compactMap({ $0.item.date }).min() {
                details.append("depuis " + model.age(oldest))
            }
            if agents > 0 { details.append(Activity.agentLabel(agents)) }
            if fresh > 0 { details.append(fresh == 1 ? "1 nouveau" : "\(fresh) nouveaux") }
            let items = !poll.titles ? [] : rows.map { row -> Snapshot.Item in
                var parts = [row.source, row.item.kind.rawValue]
                if let time = row.item.date { parts.append("depuis " + model.age(time)) }
                if model.isNew(row) { parts.append("Nouveau") }
                var detail = parts.joined(separator: " · ")
                if row.item.agents > 0 { detail += "\n" + Activity.agentLabel(row.item.agents) }
                let title = row.item.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return Snapshot.Item(title: title.isEmpty ? "Sans titre" : String(title.prefix(240)).replacingOccurrences(of: "\n", with: " "),
                    detail: detail, link: row.item.threadLink?.absoluteString)
            }
            return Snapshot.Group(label: state.label, count: rows.count,
                                  detail: details.joined(separator: " · "), items: items)
        }
        return Snapshot(mood: mood.rawValue, label: label, count: count, nightcap: nightcap,
                        gesture: gesture.map { String(describing: $0) },
                        readAt: demoing || !report.available.contains(LocalStatus.host) ? nil : date.timeIntervalSince1970,
                        groups: groups,
                        sources: report.available, unavailable: report.unavailable)
    }
}

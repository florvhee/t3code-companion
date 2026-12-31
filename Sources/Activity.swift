import Foundation

enum ActivityState: Int, CaseIterable {
    case input, working, waiting, failed, finished

    var label: String {
        switch self {
        case .input: return "À toi"
        case .working: return "En cours"
        case .waiting: return "En attente"
        case .failed: return "Échec · 24 h"
        case .finished: return "Terminé · 24 h"
        }
    }

    init?(status: String, asks: Bool, agents: Int) {
        if asks { self = .input; return }
        switch status {
        case "running", "preparing", "starting": self = .working
        case _ where agents > 0: self = .waiting
        case "queued", "waiting", "paused": self = .waiting
        case "completed": self = .finished
        case "failed": self = .failed
        default: return nil
        }
    }
}

struct ActivityItem: Equatable {
    enum Kind: String { case thread = "Fil", workflow = "Workflow" }
    let kind: Kind
    let state: ActivityState
    let date: Date?
    var title: String?
    var threadLink: URL?
    var agents = 0
}

// Each adapter owns its storage/transport. A missing result is distinct from an idle host.
protocol ActivitySource {
    var name: String { get }
    // Its last activity is too old to trust. What remains readable still counts.
    var silent: Bool { get }
    func read(showTitles: Bool, since: Date) -> [ActivityItem]?
}

extension ActivitySource {
    var silent: Bool { false }
}

struct ActivityReport: Equatable {
    struct Row: Equatable {
        let source: String
        let item: ActivityItem
    }

    var rows: [Row] = []
    var available: [String] = []
    var unavailable: [String] = []

    init(sources: [ActivitySource], showTitles: Bool, now: Date = Date()) {
        for source in sources {
            guard let items = source.read(showTitles: showTitles, since: now.addingTimeInterval(-86400)) else {
                unavailable.append(source.name)
                continue
            }
            if source.silent { unavailable.append(source.name) } else { available.append(source.name) }
            for item in items {
                let safe = showTitles ? item : ActivityItem(kind: item.kind, state: item.state,
                    date: item.date, title: nil, agents: item.agents)
                rows.append(Row(source: source.name, item: safe))
            }
        }
        rows.sort {
            if $0.item.state != $1.item.state { return $0.item.state.rawValue < $1.item.state.rawValue }
            return ($0.item.date ?? .distantPast) > ($1.item.date ?? .distantPast)
        }
    }

    var activity: Activity? {
        guard !available.isEmpty else { return nil }
        var result = Activity()
        for row in rows {
            result.agents += row.item.agents
            switch row.item.state {
            case .input:
                if row.item.kind == .thread { result.questions += 1 }
                else { result.decisions += 1 }
            case .working: result.working += 1
            case .waiting: result.waiting += 1
            case .finished: result.completed += 1
            case .failed: result.failed += 1
            }
        }
        return result
    }
}

struct DemoSource: ActivitySource {
    static let sequence: [(Mood, Gesture?)] = [(.resting,nil), (.working,nil), (.waiting,nil),
        (.happy,nil), (.failed,nil), (.offline,nil), (.resting,.stretch), (.working,.coffee),
        (.resting,.sandwich), (.working,.tea), (.resting,.yawn), (.happy,nil), (.happy,.dance)]

    let name = "Démo"
    let mood: Mood

    func read(showTitles: Bool, since: Date) -> [ActivityItem]? {
        if mood == .offline { return nil }
        var items = [ActivityItem]()
        func add(_ kind: ActivityItem.Kind, _ state: ActivityState, _ name: String, _ minutes: Int) {
            items.append(ActivityItem(kind: kind, state: state,
                date: since.addingTimeInterval(86400 - Double(minutes * 60)), title: showTitles ? name : nil))
        }
        if mood == .waiting {
            add(.thread, .input, "Valider la maquette", 1)
            add(.workflow, .input, "Vérifier le bon à tirer", 2)
        }
        if mood == .waiting || mood == .working {
            add(.thread, .working, "Tests du panier", 4)
            add(.workflow, .waiting, "Résultats de la compilation", 7)
        }
        if mood == .failed { add(.thread, .failed, "Validation du catalogue", 2) }
        add(.thread, .finished, "Exporter les factures en PDF", 3)
        return items
    }
}

#if canImport(Combine)
import Combine
extension ActivityModel: ObservableObject {}
#endif

// Changing privacy mode invalidates every older read, including one already in flight.
final class ActivityModel {
    #if canImport(Combine)
    @Published
    #endif
    private(set) var report: ActivityReport?
    #if canImport(Combine)
    @Published
    #endif
    private(set) var showTitles = false
    private(set) var revision = 0
    #if canImport(Combine)
    @Published
    #endif
    private(set) var now = Date()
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
        lastRead = result.available.contains(LocalStatus.host) ? readAt : nil
        if report != result || abs(readAt.timeIntervalSince(now)) >= 15 { now = readAt }
        if report != result { report = result }
        return true
    }
}

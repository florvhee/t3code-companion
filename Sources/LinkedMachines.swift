import Foundation

// A machine connected to T3 Code, as last seen by the desktop app on this one.
struct LinkedMachine: ActivitySource {
    // T3 saves a machine's threads at each step of the work and never says when a
    // connection drops. A long silence means "unknown", not "still working".
    // A laptop goes to sleep, so it gets less time than a server.
    static let patience: TimeInterval = 1800
    static let serverPatience: TimeInterval = 7200

    let name: String
    let silent: Bool
    private let items: [ActivityItem]

    fileprivate init(machine: Machine?, environment: String, threads: [Shell.Thread], now: Date) {
        name = machine?.config.environment.label ?? "Autre machine"
        let patience = machine?.staysOn == true ? Self.serverPatience : Self.patience
        let items = threads.compactMap { $0.item(environment: environment) }
        let latest = threads.compactMap { Shell.date($0.updatedAt) }.max() ?? .distantPast
        silent = now.timeIntervalSince(latest) > patience && items.contains(where: Self.isLive)
        // A pending question is silent by nature. It stays until T3 says otherwise,
        // without the subagents that were running beside it.
        self.items = !silent ? items : items.compactMap { item in
            guard Self.isLive(item) else { return item }
            guard item.state == .input else { return nil }
            var item = item
            item.agents = 0
            return item
        }
    }

    func read(showTitles: Bool, since: Date) -> [ActivityItem]? {
        items.compactMap { item in
            if item.state == .finished || item.state == .failed {
                guard let date = item.date, date >= since else { return nil }
            }
            var item = item
            // Titles of other machines are never decoded, even when the panel shows titles.
            item.title = showTitles ? "Titre masqué" : nil
            return item
        }
    }

    private static func isLive(_ item: ActivityItem) -> Bool {
        item.state == .working || item.agents > 0
    }
}

// Not thread-safe: use from one queue.
final class LinkedMachines {
    private let cache: DesktopCache
    private let environmentFile: URL
    private var shells: [Shell] = []
    private var machines: [String: Machine] = [:]
    private var signature: [String] = []
    private var readAt = Date.distantPast

    init(cache: DesktopCache = DesktopCache(), environmentFile: URL = LocalStatus.environmentFile) {
        self.cache = cache
        self.environmentFile = environmentFile
    }

    func sources(now: Date = Date()) -> [ActivitySource] {
        refresh(now: now)
        // This machine is in the list too, and its own database knows better.
        let own = (try? String(contentsOf: environmentFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return shells.filter { $0.environmentId != own }
            .map { LinkedMachine(machine: machines[$0.environmentId], environment: $0.environmentId,
                                 threads: $0.snapshot.threads, now: now) }
            .sorted { $0.name < $1.name }
    }

    func items() -> [ActivityItem] {
        sources().flatMap { $0.read(showTitles: false, since: Date()) ?? [] }
    }

    private func refresh(now: Date) {
        let current = files()
        guard current != signature || current.isEmpty else { readAt = now; return }
        do {
            let documents = try cache.documents()
            let decoder = JSONDecoder()
            shells = try documents.threads.map { try decoder.decode(Shell.self, from: $0) }
            machines = [:]
            for case let machine? in documents.machines.map({ try? decoder.decode(Machine.self, from: $0) }) {
                machines[machine.environmentId] = machine
            }
            signature = current
            readAt = now
        } catch where now.timeIntervalSince(readAt) < 60 {
            // T3 was tidying its files during the read. Keep the last result and retry.
        } catch {
            shells = []
        }
    }

    private func files() -> [String] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: cache.folder, includingPropertiesForKeys: Array(keys))) ?? []
        return files.filter { ["ldb", "log"].contains($0.pathExtension) }.map { file in
            let values = try? file.resourceValues(forKeys: keys)
            return "\(file.lastPathComponent) \(values?.fileSize ?? 0) \(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }.sorted()
    }
}

private struct Machine: Decodable {
    struct Config: Decodable { let environment: Environment }
    struct Environment: Decodable { let label: String; let platform: Platform?; let alwaysOn: Bool? }
    struct Platform: Decodable { let machine: String? }
    let environmentId: String
    let config: Config

    // T3 measures alwaysOn over two days. Until then, only a server or a cloud machine counts.
    var staysOn: Bool {
        let kind = config.environment.platform?.machine
        return kind != "laptop" && config.environment.alwaysOn ?? (kind == "server" || kind == "cloud")
    }
}

// The saved list also holds titles and message excerpts. Only these fields are decoded.
private struct Shell: Decodable {
    struct Snapshot: Decodable { let threads: [Thread] }
    struct Request: Decodable { let kind: String; let createdAt: String }
    struct Lineage: Decodable { let relationshipToParent: String? }
    struct Thread: Decodable {
        let id: String
        let status: String
        let updatedAt: String
        let archivedAt: String?
        let lineage: Lineage?
        let pendingRuntimeRequest: Request?
        let runningSubagentCount: Int?
        let latestRunRequestedAt: String?
        let latestRunCompletedAt: String?

        func item(environment: String) -> ActivityItem? {
            let request = pendingRuntimeRequest.flatMap { LocalStatus.requestKinds.contains($0.kind) ? $0 : nil }
            let agents = runningSubagentCount ?? 0
            guard archivedAt == nil, request != nil || lineage?.relationshipToParent != "subagent",
                  let state = ActivityState(status: status, asks: request != nil, agents: agents) else { return nil }
            let done = state == .finished || state == .failed
            return ActivityItem(kind: .thread, state: state,
                date: Shell.date(request?.createdAt ?? (done ? latestRunCompletedAt : latestRunRequestedAt)), title: nil,
                threadLink: LocalStatus.threadLink(environment: environment, thread: id), agents: agents)
        }
    }
    let environmentId: String
    let snapshot: Snapshot

    private static let precise: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let seconds = ISO8601DateFormatter()

    static func date(_ text: String?) -> Date? {
        text.flatMap { precise.date(from: $0) ?? seconds.date(from: $0) }
    }
}

import Foundation
import SQLite3

private let readable: [String: Set<String>] = [
    "orchestration_v2_projection_threads": ["thread_id", "deleted_at", "archived_at"],
    "orchestration_v2_projection_runs": ["thread_id", "ordinal", "status", "requested_at", "completed_at"],
    "orchestration_v2_projection_runtime_requests": ["thread_id", "kind", "created_at", "resolved_at", "status"],
    "orchestration_v2_projection_subagents": [
        "subagent_id", "thread_id", "child_thread_id", "status", "started_at", "completed_at"
    ],
    "workflow_runs": ["run_id", "status", "updated_at", "ended_at"],
    "workflow_steps": ["run_id", "thread_id", "kind", "status", "started_at"],
]

enum T3Destination: Equatable {
    case application
    case thread(URL)
}

struct LocalStatus: ActivitySource {
    #if os(Linux)
    static let host = "Linux"
    #else
    static let host = "Mac"
    #endif
    let name = host
    static let requestKinds = ["command", "file-read", "file-change", "permission", "mcp-elicitation", "user_input"]
    private static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3/userdata")
    static let environmentFile = folder.appendingPathComponent("environment-id")
    var path = folder.appendingPathComponent("statev2.sqlite").path

    static func restrictReads(_ db: OpaquePointer, showTitles: Bool = false) -> Bool {
        // The context is a non-nil flag only on this short-lived, opted-in connection.
        sqlite3_set_authorizer(db, { context, action, table, column, _, _ in
            switch action {
            case SQLITE_SELECT, SQLITE_RECURSIVE: return SQLITE_OK
            case SQLITE_FUNCTION:
                guard let column, ["max", "min", "count"].contains(String(cString: column)) else { return SQLITE_DENY }
                return SQLITE_OK
            case SQLITE_READ:
                guard let table, let column else { return SQLITE_DENY }
                let name = String(cString: table), field = String(cString: column)
                if context != nil, field == "title",
                   name == "orchestration_v2_projection_threads" || name == "workflow_runs" {
                    return SQLITE_OK
                }
                return readable[name]?.contains(field) == true ? SQLITE_OK : SQLITE_DENY
            default: return SQLITE_DENY
            }
        }, showTitles ? UnsafeMutableRawPointer(db) : nil) == SQLITE_OK
    }

    private enum Selection {
        case summary, titles, shortcut

        var threadFields: String {
            switch self {
            case .summary: return "NULL, NULL"
            case .titles: return "t.title, t.thread_id"
            case .shortcut: return "NULL, q.thread_id"
            }
        }
    }

    // A turn can finish before its delegates, even across follow-up turns. Walk
    // ownership up to the visible thread. UNION deduplicates repeated ownership
    // edges and terminates cycles. Only explicit requests can surface a child row.
    private static func query(_ selection: Selection) -> String {
        """
        WITH RECURSIVE requests AS (
          SELECT thread_id, MIN(created_at) AS since FROM orchestration_v2_projection_runtime_requests
          WHERE resolved_at IS NULL AND status = 'pending'
            AND kind IN (\(requestKinds.map { "'\($0)'" }.joined(separator: ",")))
          GROUP BY thread_id
        ), choices AS (
          SELECT run_id, MIN(started_at) AS since FROM workflow_steps
          WHERE kind = 'ask' AND status = 'running'
          GROUP BY run_id
        ), delegates(thread_id, subagent_id, started_at, completed_at) AS (
          SELECT thread_id, subagent_id, started_at, completed_at
          FROM orchestration_v2_projection_subagents
          WHERE (status IN ('pending','running','waiting') AND completed_at IS NULL)
             OR completed_at >= ?1
          UNION
          SELECT owner.thread_id, d.subagent_id, d.started_at, d.completed_at
          FROM delegates d JOIN orchestration_v2_projection_subagents owner
            ON owner.child_thread_id = d.thread_id
        ), activity AS (
          SELECT d.thread_id,
                 COUNT(CASE WHEN d.completed_at IS NULL THEN d.subagent_id END) AS agents,
                 MAX(CASE WHEN d.completed_at IS NULL THEN d.started_at END) AS started_at,
                 MAX(d.completed_at) AS completed_at
          FROM delegates d
          WHERE NOT EXISTS (SELECT 1 FROM orchestration_v2_projection_subagents owner
                            WHERE owner.child_thread_id = d.thread_id)
          GROUP BY d.thread_id
        )
        SELECT 0, r.status, q.thread_id IS NOT NULL,
               CASE WHEN q.thread_id IS NOT NULL THEN q.since
                    WHEN a.started_at IS NOT NULL THEN a.started_at
                    WHEN r.status IN ('completed','failed') AND a.completed_at > r.completed_at THEN a.completed_at
                    WHEN r.status IN ('completed','failed') THEN r.completed_at ELSE r.requested_at END,
               \(selection.threadFields), a.agents
        FROM orchestration_v2_projection_threads t
        LEFT JOIN requests q ON q.thread_id = t.thread_id
        LEFT JOIN activity a ON a.thread_id = t.thread_id
        LEFT JOIN orchestration_v2_projection_runs r ON r.thread_id = t.thread_id
          AND r.ordinal = (SELECT MAX(last.ordinal)
            FROM orchestration_v2_projection_runs last WHERE last.thread_id = t.thread_id)
        WHERE t.archived_at IS NULL AND t.deleted_at IS NULL AND
          (q.thread_id IS NOT NULL OR (
            (a.agents > 0 OR r.status IN ('queued','preparing','starting','running','waiting')
             OR (r.status IN ('completed','failed') AND (r.completed_at >= ?1 OR a.completed_at >= ?1)))
            AND NOT EXISTS (SELECT 1 FROM orchestration_v2_projection_subagents owner
                            WHERE owner.child_thread_id = t.thread_id)
            AND NOT EXISTS (SELECT 1 FROM workflow_steps s WHERE s.thread_id = t.thread_id)
          ))
        UNION ALL
        SELECT 1, w.status, c.run_id IS NOT NULL,
          CASE WHEN c.run_id IS NOT NULL THEN c.since
               WHEN w.status IN ('completed','failed') THEN w.ended_at ELSE w.updated_at END,
          \(selection == .titles ? "w.title" : "NULL"), NULL, 0
        FROM workflow_runs w
        LEFT JOIN choices c ON c.run_id = w.run_id AND w.status IN ('running','waiting')
        WHERE w.status IN ('running','waiting','paused','queued')
          OR (w.status IN ('completed','failed') AND w.ended_at >= ?1)
        """
    }

    static func threadLink(environment: String?, thread: String?) -> URL? {
        guard let environment, UUID(uuidString: environment) != nil,
              let thread, !thread.isEmpty, !thread.contains("/"), thread != ".", thread != ".." else { return nil }
        var link = URLComponents()
        link.scheme = "t3code"
        link.host = "threads"
        link.path = "/\(environment)/\(thread)"
        return link.url
    }

    func read(showTitles: Bool, since: Date) -> [ActivityItem]? {
        read(showTitles ? .titles : .summary, since: since)
    }

    // Only a successful read can distinguish an empty inbox from an unavailable one.
    func shortcutDestination(linked: [ActivityItem] = []) -> T3Destination? {
        guard let own = read(.shortcut, since: Date()) else { return nil }
        let requests = (own + linked).filter { $0.state == .input }
        if requests.isEmpty { return .application }
        guard requests.count == 1, let link = requests[0].threadLink else { return nil }
        return .thread(link)
    }

    private func read(_ selection: Selection, since: Date) -> [ActivityItem]? {
        let showTitles = selection == .titles
        var handle: OpaquePointer?
        let result = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(handle) }
        guard result == SQLITE_OK, let db = handle, sqlite3_db_readonly(db, "main") == 1,
              Self.restrictReads(db, showTitles: showTitles) else { return nil }
        sqlite3_busy_timeout(db, 100)
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_prepare_v2(db, Self.query(selection), -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_text(stmt, 1, iso.string(from: since), -1, copy) == SQLITE_OK else { return nil }

        func string(_ i: Int32) -> String? {
            sqlite3_column_text(stmt, i).map { String(cString: $0) }
        }
        let environmentFile = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("environment-id")
        let environment = selection != .summary ? (try? String(contentsOf: environmentFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) : nil
        let seconds = ISO8601DateFormatter()
        var items: [ActivityItem] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                let asks = sqlite3_column_int(stmt, 2) != 0
                let agents = Int(sqlite3_column_int64(stmt, 6))
                guard let state = ActivityState(status: string(1) ?? "", asks: asks, agents: agents) else { continue }
                items.append(ActivityItem(kind: sqlite3_column_int(stmt, 0) == 0 ? .thread : .workflow,
                    state: state, date: string(3).flatMap { iso.date(from: $0) ?? seconds.date(from: $0) },
                    title: showTitles ? string(4) : nil,
                    threadLink: Self.threadLink(environment: environment, thread: string(5)), agents: agents))
            case SQLITE_DONE: return items
            default: return nil
            }
        }
    }
}

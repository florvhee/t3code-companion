import Foundation
import SQLite3

private let readable: [String: Set<String>] = [
    "orchestration_v2_projection_threads": ["thread_id", "deleted_at", "archived_at"],
    "orchestration_v2_projection_runs": ["thread_id", "ordinal", "status", "requested_at", "completed_at"],
    "orchestration_v2_projection_runtime_requests": ["thread_id", "kind", "resolved_at", "status"],
    "orchestration_v2_projection_subagents": ["child_thread_id"],
    "workflow_runs": ["run_id", "status", "updated_at", "ended_at"],
    "workflow_steps": ["run_id", "thread_id", "kind", "status"],
]

struct LocalStatus: ActivitySource {
    let name = "Mac"
    var path = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".t3/userdata/statev2.sqlite").path

    static func restrictReads(_ db: OpaquePointer, showTitles: Bool = false) -> Bool {
        // The context is a non-nil flag only on this short-lived, opted-in connection.
        sqlite3_set_authorizer(db, { context, action, table, column, _, _ in
            switch action {
            case SQLITE_SELECT: return SQLITE_OK
            case SQLITE_FUNCTION:
                guard let column, String(cString: column) == "max" else { return SQLITE_DENY }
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

    // One row per latest thread run or workflow. Hidden agent threads only surface
    // when they have their own pending user request. A sleep or tool call never counts.
    private static func query(showTitles: Bool) -> String {
        """
        WITH requests AS (
          SELECT DISTINCT thread_id FROM orchestration_v2_projection_runtime_requests
          WHERE resolved_at IS NULL AND status = 'pending'
            AND kind IN ('command','file-read','file-change','permission','mcp-elicitation','user_input')
        )
        SELECT 0, r.status, q.thread_id IS NOT NULL,
               CASE WHEN r.status IN ('completed','failed') THEN r.completed_at ELSE r.requested_at END,
               \(showTitles ? "t.title, t.thread_id" : "NULL, NULL")
        FROM orchestration_v2_projection_threads t
        LEFT JOIN requests q ON q.thread_id = t.thread_id
        LEFT JOIN orchestration_v2_projection_runs r ON r.thread_id = t.thread_id
          AND r.ordinal = (SELECT MAX(last.ordinal)
            FROM orchestration_v2_projection_runs last WHERE last.thread_id = t.thread_id)
        WHERE t.archived_at IS NULL AND t.deleted_at IS NULL AND
          (q.thread_id IS NOT NULL OR (
            (r.status IN ('queued','preparing','starting','running','waiting')
             OR (r.status IN ('completed','failed') AND r.completed_at >= ?1))
            AND NOT EXISTS (SELECT 1 FROM orchestration_v2_projection_subagents a
                            WHERE a.child_thread_id = t.thread_id)
            AND NOT EXISTS (SELECT 1 FROM workflow_steps s WHERE s.thread_id = t.thread_id)
          ))
        UNION ALL
        SELECT 1, w.status, EXISTS (
            SELECT 1 FROM workflow_steps s WHERE s.run_id = w.run_id
              AND w.status IN ('running','waiting') AND s.kind = 'ask' AND s.status = 'running'
          ), CASE WHEN w.status IN ('completed','failed') THEN w.ended_at ELSE w.updated_at END,
          \(showTitles ? "w.title" : "NULL"), NULL
        FROM workflow_runs w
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
        guard sqlite3_prepare_v2(db, Self.query(showTitles: showTitles), -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_text(stmt, 1, iso.string(from: since), -1, copy) == SQLITE_OK else { return nil }

        func string(_ i: Int32) -> String? {
            sqlite3_column_text(stmt, i).map { String(cString: $0) }
        }
        let environmentFile = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("environment-id")
        let environment = showTitles ? (try? String(contentsOf: environmentFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) : nil
        var items: [ActivityItem] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                let asks = sqlite3_column_int(stmt, 2) != 0
                guard let state = ActivityState(status: string(1) ?? "", asks: asks) else { continue }
                items.append(ActivityItem(kind: sqlite3_column_int(stmt, 0) == 0 ? .thread : .workflow,
                    state: state, date: string(3).flatMap(iso.date), title: showTitles ? string(4) : nil,
                    threadLink: Self.threadLink(environment: environment, thread: string(5))))
            case SQLITE_DONE: return items
            default: return nil
            }
        }
    }
}

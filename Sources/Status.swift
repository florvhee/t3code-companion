import Foundation
import SQLite3

struct Activity: Equatable {
    var working = 0
    var questions = 0
    var decisions = 0
    var completed = 0
    var failed = 0
}

enum Mood: String, CaseIterable {
    case resting, working, waiting, happy, failed, offline

    var label: String {
        switch self {
        case .resting: return "Au repos"
        case .working: return "En cours"
        case .waiting: return "Une réponse est attendue"
        case .happy: return "Travail terminé"
        case .failed: return "Une tâche a échoué"
        case .offline: return "État local indisponible"
        }
    }
}

struct Reactions {
    private var previous: Activity?
    private var recent: Mood = .resting
    private var expires: TimeInterval = 0

    mutating func update(_ activity: Activity?, now: TimeInterval) -> Mood {
        guard let activity else {
            previous = nil
            expires = 0
            return .offline
        }
        if let old = previous {
            if activity.failed > old.failed {
                recent = .failed
                expires = now + 15
            } else if activity.completed > old.completed && (recent != .failed || expires <= now) {
                recent = .happy
                expires = now + 6
            }
        }
        previous = activity
        if activity.questions + activity.decisions > 0 { return .waiting }
        if now < expires { return recent }
        return activity.working > 0 ? .working : .resting
    }
}

// This is an allowlist of individual columns. A new read of a title, message or
// JSON payload must fail even if a future query accidentally asks for one.
private let readable: [String: Set<String>] = [
    "orchestration_v2_projection_threads": ["thread_id", "deleted_at", "archived_at"],
    "orchestration_v2_projection_runs": ["thread_id", "ordinal", "status"],
    "orchestration_v2_projection_runtime_requests": ["thread_id", "resolved_at", "status"],
    "workflow_runs": ["run_id", "status"],
    "workflow_steps": ["run_id", "kind", "status"],
]

enum LocalStatus {
    static let path = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".t3/userdata/statev2.sqlite").path

    static func restrictReads(_ db: OpaquePointer) -> Bool {
        sqlite3_set_authorizer(db, { _, action, table, column, _, _ in
            switch action {
            case SQLITE_SELECT: return SQLITE_OK
            case SQLITE_FUNCTION:
                guard let column, ["sum", "count", "max"].contains(String(cString: column)) else {
                    return SQLITE_DENY
                }
                return SQLITE_OK
            case SQLITE_READ:
                guard let table, let column,
                      readable[String(cString: table)]?.contains(String(cString: column)) == true
                else { return SQLITE_DENY }
                return SQLITE_OK
            default: return SQLITE_DENY
            }
        }, nil) == SQLITE_OK
    }

    // Only the latest run of each visible thread contributes to the snapshot.
    private static let sql = """
        SELECT
          SUM(r.status IN ('queued','preparing','starting','running','waiting')),
          SUM(EXISTS (
            SELECT 1 FROM orchestration_v2_projection_runtime_requests q
            WHERE q.thread_id = t.thread_id AND q.resolved_at IS NULL
              AND q.status NOT IN ('resolved','cancelled','canceled','failed','expired','completed',
                                   'declined','denied','superseded','timed_out')
          )),
          SUM(r.status = 'completed'),
          SUM(r.status = 'failed'),
          (SELECT COUNT(DISTINCT w.run_id)
           FROM workflow_runs w JOIN workflow_steps s ON s.run_id = w.run_id
           WHERE w.status IN ('running','waiting') AND s.kind = 'ask'
             AND s.status IN ('waiting','running','pending')),
          (SELECT SUM(status = 'running') FROM workflow_runs),
          (SELECT SUM(status = 'completed') FROM workflow_runs),
          (SELECT SUM(status = 'failed') FROM workflow_runs)
        FROM orchestration_v2_projection_threads t
        LEFT JOIN orchestration_v2_projection_runs r ON r.thread_id = t.thread_id
          AND r.ordinal = (SELECT MAX(last.ordinal)
            FROM orchestration_v2_projection_runs last WHERE last.thread_id = t.thread_id)
        WHERE t.archived_at IS NULL AND t.deleted_at IS NULL
        """

    static func read(path: String = path) -> Activity? {
        var handle: OpaquePointer?
        let result = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(handle) }
        guard result == SQLITE_OK, let db = handle, sqlite3_db_readonly(db, "main") == 1,
              restrictReads(db) else { return nil }
        sqlite3_busy_timeout(db, 100)
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        func count(_ i: Int32) -> Int { Int(sqlite3_column_int64(stmt, i)) }
        return Activity(working: count(0) + count(5), questions: count(1), decisions: count(4),
                        completed: count(2) + count(6), failed: count(3) + count(7))
    }
}

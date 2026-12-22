import AppKit
import SQLite3

@main
struct Checks {
    static func main() throws {
        reactions()
        try storage()
        rendering()
        print("OK · Reactions, local counts, data boundaries, panel and drawings")
    }

    static func reactions() {
        var fox = Reactions()
        precondition(fox.update(Activity(completed: 4), now: 0) == .resting)
        precondition(fox.update(Activity(working: 2, completed: 4), now: 1) == .working)
        precondition(fox.update(Activity(working: 1, questions: 1, completed: 4), now: 2) == .waiting)
        precondition(fox.update(Activity(working: 1, decisions: 1, completed: 4), now: 3) == .waiting)
        precondition(fox.update(Activity(working: 1, completed: 5), now: 4) == .happy)
        precondition(fox.update(Activity(working: 1, completed: 5), now: 10) == .working)
        precondition(fox.update(Activity(completed: 5, failed: 1), now: 11) == .failed)
        precondition(fox.update(Activity(completed: 6, failed: 1), now: 12) == .failed)
        precondition(fox.update(Activity(completed: 6, failed: 1), now: 26) == .resting)
        precondition(fox.update(nil, now: 27) == .offline)
        precondition(fox.update(Activity(completed: 30), now: 28) == .resting)
    }

    static func storage() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let url = folder.appendingPathComponent("fixture.sqlite")
        precondition(LocalStatus.read(path: url.path) == nil)
        precondition(!fm.fileExists(atPath: url.path))
        var handle: OpaquePointer?
        precondition(sqlite3_open(url.path, &handle) == SQLITE_OK)
        let db = handle!
        defer { sqlite3_close(db) }
        func execute(_ sql: String) {
            precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        }
        execute("""
            PRAGMA journal_mode = WAL;
            CREATE TABLE orchestration_v2_projection_threads(thread_id, archived_at, deleted_at, title);
            CREATE TABLE orchestration_v2_projection_runs(thread_id, ordinal, status);
            CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, resolved_at, status, payload);
            CREATE TABLE messages(body);
            """)
        precondition(LocalStatus.read(path: url.path) == nil)
        execute("""
            CREATE TABLE workflow_runs(run_id, status);
            CREATE TABLE workflow_steps(run_id, kind, status);
            """)
        precondition(LocalStatus.read(path: url.path) == Activity())
        execute("""
            INSERT INTO workflow_runs VALUES ('a','waiting'), ('b','waiting'), ('c','completed'), ('d','running');
            INSERT INTO workflow_steps VALUES ('a','ask','running'), ('a','ask','waiting'),
                ('b','sleep','running'), ('c','ask','running');
            """)
        precondition(LocalStatus.read(path: url.path) == Activity(working: 1, decisions: 1, completed: 1))
        execute("""
            INSERT INTO orchestration_v2_projection_threads VALUES
                (1,NULL,NULL,'private'), (2,1,NULL,''), (3,NULL,1,''), (4,NULL,NULL,''), (5,NULL,NULL,'');
            INSERT INTO orchestration_v2_projection_runs VALUES
                (1,1,'failed'), (1,2,'running'), (2,1,'running'), (3,1,'failed'),
                (4,1,'completed'), (5,1,'failed');
            INSERT INTO orchestration_v2_projection_runtime_requests VALUES
                (1,NULL,'pending','private'), (1,NULL,'pending',''), (2,NULL,'pending',''),
                (3,NULL,'pending',''), (4,1,'pending',''), (5,NULL,'cancelled','');
            """)
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let logBefore = try Data(contentsOf: wal)
        precondition(!logBefore.isEmpty)
        let bytes = try Data(contentsOf: url)
        precondition(LocalStatus.read(path: url.path) ==
                     Activity(working: 2, questions: 1, decisions: 1, completed: 2, failed: 1))
        let after = try Data(contentsOf: url)
        let logAfter = try Data(contentsOf: wal)
        precondition(bytes == after && logBefore == logAfter)
        execute("UPDATE workflow_runs SET status = 'completed' WHERE run_id = 'a'")
        precondition(LocalStatus.read(path: url.path)?.decisions == 0)
        precondition(LocalStatus.restrictReads(db))
        for query in ["SELECT title FROM orchestration_v2_projection_threads",
                      "SELECT payload FROM orchestration_v2_projection_runtime_requests",
                      "SELECT body FROM messages", "DELETE FROM workflow_runs", "PRAGMA user_version"] {
            precondition(sqlite3_exec(db, query, nil, nil, nil) == SQLITE_AUTH)
        }
    }

    @MainActor static func rendering() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let view = PetView(frame: NSRect(x: 0, y: 0, width: 120, height: 108))
        let panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = view
        var pictures = Set<Data>()
        for mood in Mood.allCases {
            view.mood = mood
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            pictures.insert(bitmap.representation(using: .png, properties: [:])!)
        }
        precondition(!panel.isVisible && pictures.count == Mood.allCases.count)
    }
}

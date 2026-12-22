import AppKit
import SQLite3

@main
struct Checks {
    static func main() throws {
        reactions()
        try storage()
        motion()
        rendering()
        print("OK · Reactions, local counts, data boundaries, motion and six animated poses")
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

    static func motion() {
        var fox = FoxAnimation()
        fox.change(to: .working, at: 100)
        let opening = fox.sample(at: 100.12)
        precondition(opening.laptop > 0 && opening.laptop < 1)
        precondition(fox.sample(at: 100.4).tap > 0 && fox.sample(at: 100.58).tap < 0)

        // A poll of the same state must not restart a gesture or replay a celebration.
        fox.change(to: .happy, at: 101)
        precondition(fox.sample(at: 101).laptop == 1)
        fox.change(to: .happy, at: 101.5)
        precondition(fox.sample(at: 101.62).jump > 12)
        precondition(fox.sample(at: 102.34).jump > 8)
        precondition(fox.sample(at: 105.62).jump == 0)
        precondition(fox.sample(at: 101.62, reducedMotion: true).jump == 0)

        fox.change(to: .waiting, at: 108)
        precondition(fox.sample(at: 109).raisedPaw == 1)
        precondition(fox.sample(at: 111).raisedPaw == 0)
        precondition(fox.sample(at: 113).raisedPaw == 1)
    }

    @MainActor static func rendering() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let view = PetView(frame: NSRect(x: 0, y: 0, width: 120, height: 108))
        let panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = view
        func frame(at time: TimeInterval) -> Data {
            view.tick(at: time)
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return bitmap.representation(using: .png, properties: [:])!
        }

        var pictures = Set<Data>()
        for (index, mood) in Mood.allCases.enumerated() {
            let start = Double(index * 10)
            view.reducedMotion = false
            view.display(mood, at: start)
            let samples = [0.30, 0.62, 1.28, 1.76, 2.55, 3.1].map { frame(at: start + $0) }
            precondition(Set(samples).count >= 5, "Static gesture for \(mood)")
            pictures.insert(samples[1])
            view.reducedMotion = true
            precondition(frame(at: start + 3.4) == frame(at: start + 4.65))
        }
        precondition(!panel.isVisible && pictures.count == Mood.allCases.count)
    }
}

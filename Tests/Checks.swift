import AppKit
import SQLite3

@main
struct Checks {
    static func main() throws {
        reactions()
        try storage()
        sourcesAndPrivacy()
        motion()
        rendering()
        print("OK · Reactions, local activity, privacy, multiple sources, motion and six animated poses")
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
        let environment = UUID().uuidString
        try (environment + "\n").write(to: folder.appendingPathComponent("environment-id"), atomically: true, encoding: .utf8)
        let local = LocalStatus(path: url.path)
        let now = ISO8601DateFormatter().date(from: "2026-03-05T12:00:00Z")!
        func read(_ titles: Bool = false) -> ActivityReport {
            ActivityReport(sources: [local], showTitles: titles, now: now)
        }
        precondition(read().activity == nil)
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
            CREATE TABLE orchestration_v2_projection_runs(thread_id, ordinal, status, requested_at, completed_at);
            CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, resolved_at, status, kind, payload_json);
            CREATE TABLE orchestration_v2_projection_subagents(child_thread_id);
            CREATE TABLE messages(body);
            """)
        precondition(read().activity == nil)
        execute("""
            CREATE TABLE workflow_runs(run_id, status, updated_at, ended_at, title, result_json);
            CREATE TABLE workflow_steps(run_id, kind, status, thread_id);
            """)
        precondition(read().activity == Activity())
        execute("""
            INSERT INTO workflow_runs(run_id,status,title,ended_at) VALUES
                ('a','waiting','Confirm',NULL), ('b','waiting','Timer',NULL),
                ('c','completed','Report','2026-03-05T08:00:00.000Z'), ('d','running','Live',NULL),
                ('e','completed','Expired','2026-03-04T11:59:59.999Z'), ('f','paused','Paused',NULL);
            INSERT INTO workflow_steps VALUES ('a','ask','running',NULL), ('a','ask','running',NULL),
                ('b','sleep','running',NULL), ('c','ask','running',NULL), ('d','agent','running',9);
            """)
        precondition(read().activity == Activity(working: 1, waiting: 2, decisions: 1, completed: 1))
        execute("""
            INSERT INTO orchestration_v2_projection_threads VALUES
                (1,NULL,NULL,'Review'), (2,1,NULL,'Archived'), (3,NULL,1,'Deleted'), (4,NULL,NULL,'Done'),
                (5,NULL,NULL,'Error'), (6,NULL,NULL,'Queued'), (7,NULL,NULL,'Internal tool'),
                (8,NULL,NULL,'Subagent'), (9,NULL,NULL,'Workflow child'), (10,NULL,NULL,'Old'),
                (11,NULL,NULL,'Stopped'), (12,NULL,NULL,'Pending job');
            INSERT INTO orchestration_v2_projection_runs(thread_id,ordinal,status,completed_at) VALUES
                (1,1,'failed','2026-03-05T10:00:00.000Z'), (1,2,'running',NULL), (2,1,'running',NULL),
                (3,1,'failed','2026-03-05T10:00:00.000Z'), (4,1,'completed','2026-03-05T09:00:00.000Z'),
                (5,1,'failed','2026-03-05T10:00:00.000Z'), (6,1,'queued',NULL), (7,1,'running',NULL),
                (8,1,'running',NULL), (9,1,'running',NULL), (10,1,'completed','2026-03-01T10:00:00.000Z'),
                (11,1,'interrupted',NULL), (12,1,'waiting',NULL);
            INSERT INTO orchestration_v2_projection_subagents VALUES (8);
            INSERT INTO orchestration_v2_projection_runtime_requests VALUES
                (1,NULL,'pending','user_input','private'), (1,NULL,'pending','command',''),
                (2,NULL,'pending','permission',''), (3,NULL,'pending','command',''),
                (4,1,'pending','file-read',''), (5,NULL,'cancelled','file-change',''),
                (6,NULL,'expired','permission',''), (7,NULL,'pending','dynamic_tool_call',''),
                (7,NULL,'pending','auth_refresh','');
            """)
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let logBefore = try Data(contentsOf: wal)
        precondition(!logBefore.isEmpty)
        let bytes = try Data(contentsOf: url)
        let hidden = read(), visible = read(true)
        precondition(hidden.activity == Activity(working: 2, waiting: 4, questions: 1, decisions: 1, completed: 2, failed: 1))
        precondition(visible.activity == hidden.activity && visible.activity?.inputCount == 2)
        precondition(hidden.rows.allSatisfy { $0.item.title == nil && $0.item.threadLink == nil })
        let link = visible.rows.first { $0.item.title == "Review" }?.item.threadLink
        precondition(link?.absoluteString == "t3code://threads/\(environment)/1")
        precondition(visible.rows.filter { $0.item.kind == .workflow }.allSatisfy { $0.item.threadLink == nil })
        precondition(LocalStatus.threadLink(environment: environment, thread: "../bad") == nil)
        precondition(LocalStatus.threadLink(environment: nil, thread: "1") == nil)
        let escaped = LocalStatus.threadLink(environment: environment, thread: "hello?prompt=example#test")
        precondition(escaped?.query == nil && escaped?.fragment == nil)
        let titles = visible.rows.compactMap { $0.item.title }
        precondition(Set(titles.prefix(2)) == ["Review", "Confirm"] && titles.suffix(2) == ["Done", "Report"])
        precondition(Set(titles) == ["Review", "Confirm", "Timer", "Report", "Live", "Paused", "Done",
                                      "Error", "Queued", "Internal tool", "Pending job"])
        let after = try Data(contentsOf: url)
        let logAfter = try Data(contentsOf: wal)
        precondition(bytes == after && logBefore == logAfter)
        execute("""
            UPDATE workflow_runs SET status = 'completed' WHERE run_id = 'a';
            UPDATE orchestration_v2_projection_runtime_requests SET status = 'resolved' WHERE thread_id = 1;
            """)
        precondition(read().activity?.inputCount == 0)
        execute("INSERT INTO orchestration_v2_projection_runtime_requests VALUES (8,NULL,'pending','permission','')")
        precondition(read().activity?.inputCount == 1)
        for titles in [false, true] {
            precondition(LocalStatus.restrictReads(db, showTitles: titles))
            for table in ["orchestration_v2_projection_threads", "workflow_runs"] {
                precondition(sqlite3_exec(db, "SELECT title FROM " + table, nil, nil, nil) == (titles ? SQLITE_OK : SQLITE_AUTH))
            }
            for query in ["SELECT payload_json FROM orchestration_v2_projection_runtime_requests",
                          "SELECT result_json FROM workflow_runs", "SELECT body FROM messages",
                          "DELETE FROM workflow_runs", "PRAGMA user_version"] {
                precondition(sqlite3_exec(db, query, nil, nil, nil) == SQLITE_AUTH)
            }
        }
    }

    static func sourcesAndPrivacy() {
        struct Mock: ActivitySource {
            let name: String
            let rows: [ActivityItem]?
            func read(showTitles: Bool, since: Date) -> [ActivityItem]? { rows }
        }
        let items = [ActivityItem(kind: .thread, state: .input, date: nil, title: "Test")]
        let mac = Mock(name: "Mac", rows: items)
        let two = ActivityReport(sources: [mac, Mock(name: "VPS", rows: items)], showTitles: true)
        precondition(two.activity?.inputCount == 2 && two.rows.map({ $0.source }) == ["Mac", "VPS"])
        let limited = ActivityReport(sources: [mac, Mock(name: "VPS", rows: nil)], showTitles: false)
        precondition(limited.activity?.inputCount == 1 && limited.unavailable == ["VPS"])
        precondition(limited.rows.first?.item.title == nil)
        let model = ActivityModel()
        precondition(!model.showTitles)
        model.setTitles(true)
        let revision = model.revision
        precondition(model.accept(two, revision: revision))
        model.setTitles(false)
        precondition(!model.accept(two, revision: revision))
        precondition(!model.showTitles && model.report == nil)
        model.setTitles(true)
        precondition(!model.accept(two, revision: revision))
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
        func badge(_ count: Int) -> Data {
            view.display(.waiting, at: 100, inputCount: count)
            return frame(at: 101)
        }
        precondition(Set([1, 2, 12, 100].map(badge)).count == 4)
        precondition(badge(100) == badge(101))
    }
}

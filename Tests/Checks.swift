#if canImport(AppKit)
import AppKit
#else
import Foundation
#endif
import SQLite3

@main
struct Checks {
    static func main() throws {
        reactions()
        try storage()
        sourcesAndPrivacy()
        try linkedMachines()
        motion()
        moments()
        gesturesAndPosition()
        #if canImport(AppKit)
        rendering()
        #else
        linuxChecks()
        #endif
        print("OK · Reactions, local activity, subagents, privacy, shortcut, multiple sources, linked machines, placement, wait times, new results, daily gestures and both mascots")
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
        precondition(local.shortcutDestination() == nil)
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
            CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, resolved_at, status, kind, payload_json, created_at);
            CREATE TABLE orchestration_v2_projection_subagents(
                subagent_id, thread_id, child_thread_id, status, started_at, completed_at, payload_json);
            CREATE TABLE messages(body);
            """)
        precondition(read().activity == nil)
        execute("""
            CREATE TABLE workflow_runs(run_id, status, updated_at, ended_at, title, result_json);
            CREATE TABLE workflow_steps(run_id, kind, status, thread_id, started_at);
            """)
        precondition(read().activity == Activity())
        precondition(local.shortcutDestination() == .application)
        execute("""
            INSERT INTO workflow_runs(run_id,status,title,ended_at) VALUES
                ('a','waiting','Confirm',NULL), ('b','waiting','Timer',NULL),
                ('c','completed','Report','2026-03-05T08:00:00.000Z'), ('d','running','Live',NULL),
                ('e','completed','Expired','2026-03-04T11:59:59.999Z'), ('f','paused','Paused',NULL);
            INSERT INTO workflow_steps(run_id,kind,status,thread_id) VALUES ('a','ask','running',NULL), ('a','ask','running',NULL),
                ('b','sleep','running',NULL), ('c','ask','running',NULL), ('d','agent','running',9);
            """)
        precondition(read().activity == Activity(working: 1, waiting: 2, decisions: 1, completed: 1))
        precondition(local.shortcutDestination() == nil)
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
            INSERT INTO orchestration_v2_projection_subagents(subagent_id,thread_id,child_thread_id,status)
                VALUES ('original',1,8,'completed');
            INSERT INTO orchestration_v2_projection_runtime_requests(thread_id,resolved_at,status,kind,payload_json) VALUES
                (1,NULL,'pending','user_input','private'), (1,NULL,'pending','command',''),
                (2,NULL,'pending','permission',''), (3,NULL,'pending','command',''),
                (4,1,'pending','file-read',''), (5,NULL,'cancelled','file-change',''),
                (6,NULL,'expired','permission',''), (7,NULL,'pending','dynamic_tool_call',''),
                (7,NULL,'pending','auth_refresh','');
            UPDATE orchestration_v2_projection_runtime_requests SET created_at = '2026-03-05T11:58:00.000Z';
            UPDATE orchestration_v2_projection_runtime_requests SET created_at = '2026-03-05T10:52:00.000Z'
                WHERE kind = 'user_input';
            UPDATE workflow_steps SET started_at = '2026-03-05T11:48:00Z' WHERE run_id = 'a';
            """)
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let logBefore = try Data(contentsOf: wal)
        precondition(!logBefore.isEmpty)
        let bytes = try Data(contentsOf: url)
        let hidden = read(), visible = read(true)
        precondition(local.shortcutDestination() == nil)
        precondition(hidden.activity == Activity(working: 2, waiting: 4, questions: 1, decisions: 1, completed: 2, failed: 1))
        precondition(visible.activity == hidden.activity && visible.activity?.inputCount == 2)
        precondition(hidden.rows.allSatisfy { $0.item.title == nil && $0.item.threadLink == nil })
        let model = ActivityModel(seenThrough: now.addingTimeInterval(-3 * 3600))
        precondition(model.accept(hidden, revision: 0, readAt: now))
        precondition(model.age(hidden.rows[0].item.date!) == "12 min")
        precondition(model.age(hidden.rows[1].item.date!) == "1 h 8 min")
        precondition(model.age(now) == "< 1 min")
        precondition(hidden.rows.filter(model.isNew).count == 1)
        precondition(visible.rows.filter(model.isNew).first?.item.title == "Error")
        precondition(!model.accept(hidden, revision: 1, readAt: now.addingTimeInterval(60)))
        precondition(model.endVisit() == now && !hidden.rows.contains(where: model.isNew))
        precondition(model.endVisit() == nil)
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
        execute("UPDATE workflow_runs SET status = 'completed' WHERE run_id = 'a'")
        // Two questions on one thread still give one target, even without title columns.
        execute("ALTER TABLE orchestration_v2_projection_threads RENAME COLUMN title TO hidden")
        execute("ALTER TABLE workflow_runs RENAME COLUMN title TO hidden")
        precondition(local.shortcutDestination() == .thread(link!))
        let remote = ActivityItem(kind: .thread, state: .input, date: nil, title: nil, threadLink: URL(string: "t3code://threads/x/y"))
        precondition(local.shortcutDestination(linked: [remote]) == nil)
        precondition(local.read(showTitles: false, since: now)!.allSatisfy { $0.title == nil && $0.threadLink == nil })
        try "bad".write(to: folder.appendingPathComponent("environment-id"), atomically: true, encoding: .utf8)
        precondition(local.shortcutDestination() == nil)
        // A technical wait needs no navigation link, title columns or environment ID.
        execute("UPDATE orchestration_v2_projection_runtime_requests SET status = 'resolved' WHERE thread_id = 1")
        precondition(local.shortcutDestination() == .application)
        try environment.write(to: folder.appendingPathComponent("environment-id"), atomically: true, encoding: .utf8)
        execute("ALTER TABLE orchestration_v2_projection_threads RENAME COLUMN hidden TO title")
        execute("ALTER TABLE workflow_runs RENAME COLUMN hidden TO title")
        precondition(read().activity?.inputCount == 0)
        precondition(local.shortcutDestination() == .application)
        precondition(local.shortcutDestination(linked: [remote]) == .thread(remote.threadLink!))
        execute("INSERT INTO orchestration_v2_projection_runtime_requests(thread_id,resolved_at,status,kind,payload_json) VALUES (8,NULL,'pending','permission','')")
        precondition(read().activity?.inputCount == 1)
        precondition(local.shortcutDestination() == .thread(URL(string: "t3code://threads/\(environment)/8")!))
        execute("UPDATE orchestration_v2_projection_runtime_requests SET status = 'pending' WHERE thread_id = 1")
        precondition(local.shortcutDestination() == nil)
        delegation(execute: execute, read: read)
        for titles in [false, true] {
            precondition(LocalStatus.restrictReads(db, showTitles: titles))
            for table in ["orchestration_v2_projection_threads", "workflow_runs"] {
                precondition(sqlite3_exec(db, "SELECT title FROM " + table, nil, nil, nil) == (titles ? SQLITE_OK : SQLITE_AUTH))
            }
            for query in ["SELECT payload_json FROM orchestration_v2_projection_runtime_requests",
                          "SELECT payload_json FROM orchestration_v2_projection_subagents",
                          "SELECT result_json FROM workflow_runs", "SELECT body FROM messages",
                          "DELETE FROM workflow_runs", "PRAGMA user_version"] {
                precondition(sqlite3_exec(db, query, nil, nil, nil) == SQLITE_AUTH)
            }
        }
    }

    static func delegation(execute: (String) -> Void, read: (Bool) -> ActivityReport) {
        execute("""
            DELETE FROM workflow_runs;
            DELETE FROM orchestration_v2_projection_runtime_requests;
            DELETE FROM orchestration_v2_projection_subagents;
            UPDATE orchestration_v2_projection_threads SET archived_at = 1 WHERE thread_id NOT IN (4,7,8);
            INSERT INTO orchestration_v2_projection_subagents VALUES
                ('old',4,7,'completed',NULL,1,NULL),
                ('first',4,7,'running','2026-03-05T08:30:00.000Z',NULL,'private'),
                ('second',4,8,'running','2026-03-05T08:45:00.000Z',NULL,'private'),
                ('idle',4,NULL,'idle',NULL,NULL,NULL),
                ('ended',4,NULL,'running',NULL,1,NULL),
                ('hidden',2,NULL,'running',NULL,NULL,NULL);
            """)
        // The last turn ended, but both child threads are still running.
        let hidden = read(false), visible = read(true)
        precondition(hidden.activity == Activity(waiting: 1, agents: 2))
        precondition(hidden.rows.count == 1 && hidden.rows[0].item.title == nil && hidden.rows[0].item.threadLink == nil)
        precondition(visible.activity == hidden.activity && visible.rows.map { $0.item.title } == ["Done"])
        var fox = Reactions()
        precondition(fox.update(hidden.activity, now: 0) == .working)
        execute("UPDATE orchestration_v2_projection_runs SET status = 'waiting' WHERE thread_id = 4")
        precondition(read(false).activity == hidden.activity)
        execute("UPDATE orchestration_v2_projection_runs SET status = 'running' WHERE thread_id = 4")
        precondition(read(false).activity == Activity(working: 1, agents: 2))
        execute("""
            UPDATE orchestration_v2_projection_runs SET status = 'completed' WHERE thread_id = 4;
            INSERT INTO orchestration_v2_projection_runtime_requests(thread_id,resolved_at,status,kind,payload_json) VALUES (8,NULL,'pending','permission','');
            """)
        execute("""
            INSERT INTO orchestration_v2_projection_runtime_requests(thread_id,status,kind,created_at)
                VALUES (4,'pending','permission','2026-03-05T11:48:00.000Z');
            """)
        let parent = read(false).rows.first { $0.item.agents == 2 }!.item
        precondition(parent.state == .input && parent.date != nil && parent.title == nil)
        execute("DELETE FROM orchestration_v2_projection_runtime_requests WHERE thread_id = 4")
        let asks = read(false).activity
        precondition(asks == Activity(waiting: 1, questions: 1, agents: 2))
        precondition(fox.update(asks, now: 1) == .waiting)
        execute("""
            DELETE FROM orchestration_v2_projection_runtime_requests;
            UPDATE orchestration_v2_projection_subagents SET status = 'completed' WHERE thread_id = 4;
            INSERT INTO orchestration_v2_projection_subagents(subagent_id,thread_id,status)
                VALUES ('nested',7,'waiting'), ('native',4,'pending');
            """)
        precondition(read(false).activity == hidden.activity)
        execute("UPDATE orchestration_v2_projection_subagents SET status = 'cancelled' WHERE subagent_id = 'native'")
        precondition(read(false).activity == Activity(waiting: 1, agents: 1))
        precondition(fox.update(read(false).activity, now: 2) == .working)
        let viewed = ISO8601DateFormatter().date(from: "2026-03-05T11:00:00Z")!
        let model = ActivityModel(seenThrough: viewed)
        execute("""
            UPDATE orchestration_v2_projection_subagents SET status = 'completed',
                completed_at = '2026-03-05T11:01:00.000Z' WHERE subagent_id = 'nested';
            """)
        precondition(read(false).rows.filter(model.isNew).count == 1)
        let finished = read(false).activity
        precondition(finished == Activity(completed: 1))
        precondition(fox.update(finished, now: 3) == .happy)
        precondition(fox.update(finished, now: 10) == .resting)
        precondition(fox.update(Activity(waiting: 1), now: 11) == .resting)
    }

    // Writes the small part of Chromium's format that T3 Code's desktop cache uses.
    struct Cache {
        typealias Bytes = [UInt8]
        let folder: URL
        static let shell: Bytes = [0, 2, 7, 1], config: Bytes = [0, 2, 4, 1]

        static func varint(_ number: Int) -> Bytes {
            number < 128 ? [UInt8(number)] : [UInt8(number & 127 | 128)] + varint(number >> 7)
        }
        static func little(_ number: Int, _ count: Int) -> Bytes { (0..<count).map { UInt8(number >> (8 * $0) & 255) } }
        static let names: [(Bytes, Bytes)] = [
            ([0, 0, 0, 0, 201, 1, 0, 120, 25] + DesktopCache.utf16("t3code:connection-runtime"), [2]),
            ([0, 2, 0, 0, 50, 7, 0], DesktopCache.utf16("shell")),
            ([0, 2, 0, 0, 50, 4, 0], DesktopCache.utf16("server-config")),
        ]
        static func text(_ json: String, wide: Bool = false) -> Bytes {
            let body = wide ? json.utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] } : Bytes(json.utf8)
            var value: Bytes = [255, 21, 254]
            value += Bytes(repeating: 0, count: 12)
            value += wide ? [255, 16, 0, 99] : [255, 16, 34]
            value += varint(body.count)
            return value + body
        }
        static func literal(_ bytes: Bytes) -> Bytes {
            var packed = varint(bytes.count)
            packed.append(62 << 2)
            packed += little(bytes.count - 1, 3)
            return packed + bytes
        }

        func log(_ entries: [(Bytes, Bytes)], from sequence: Int) throws {
            var record = Self.little(sequence, 8) + Self.little(entries.count, 4)
            for (key, value) in entries {
                record.append(1)
                record += Self.varint(key.count) + key
                record += Self.varint(value.count) + value
            }
            var file = Bytes(), rest = record[...], first = true
            while first || !rest.isEmpty {
                let room = 32768 - file.count % 32768
                if room < 7 { file += Bytes(repeating: 0, count: room); continue }
                let part = rest.prefix(room - 7)
                rest = rest.dropFirst(part.count)
                let type: UInt8 = first ? (rest.isEmpty ? 1 : 2) : (rest.isEmpty ? 4 : 3)
                file += [0, 0, 0, 0] + Self.little(part.count, 2)
                file.append(type)
                file += part
                first = false
            }
            try Data(file).write(to: folder.appendingPathComponent("000009.log"))
        }

        func table(_ entries: [(Bytes, Bytes)], sequence: Int) throws {
            func block(_ rows: [(Bytes, Bytes)]) -> Bytes {
                var bytes = Bytes()
                for (key, value) in rows {
                    bytes.append(0)
                    bytes += Self.varint(key.count) + Self.varint(value.count)
                    bytes += key + value
                }
                return bytes + Self.little(0, 4) + Self.little(1, 4)
            }
            var file = Bytes(), index: [(Bytes, Bytes)] = []
            func add(_ bytes: Bytes, packed: Bool) -> Bytes {
                let stored = packed ? Self.literal(bytes) : bytes
                let handle = Self.varint(file.count) + Self.varint(stored.count)
                file += stored
                file += [packed ? 1 : 0, 0, 0, 0, 0]
                return handle
            }
            for (step, entry) in entries.sorted(by: { $0.0.lexicographicallyPrecedes($1.0) }).enumerated() {
                let key = entry.0 + [1] + Self.little(sequence, 7)
                index.append((key, add(block([(key, entry.1)]), packed: step % 2 == 0)))
            }
            let handle = add(block(index), packed: false)
            var footer: Bytes = [0, 0] + handle
            footer += Bytes(repeating: 0, count: 48 - footer.count)
            file += footer
            try Data(file).write(to: folder.appendingPathComponent("000005.ldb"))
        }
    }

    static func linkedMachines() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let cache = Cache(folder: root.appendingPathComponent("app.indexeddb.leveldb"))
        try fm.createDirectory(at: cache.folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let own = UUID().uuidString.lowercased(), other = UUID().uuidString.lowercased()
        let environmentFile = root.appendingPathComponent("environment-id")
        try (own + "\n").write(to: environmentFile, atomically: true, encoding: .utf8)
        let now = ISO8601DateFormatter().date(from: "2026-03-05T12:00:00Z")!
        func machines() -> LinkedMachines {
            LinkedMachines(cache: DesktopCache(folder: cache.folder), environmentFile: environmentFile)
        }
        func thread(_ id: String, _ status: String, updated: String = "11:59:30", ended: String = "05T11:55:00",
                    archived: Bool = false, asks: Bool = false, agents: Int = 0, parent: String = "null") -> String {
            """
            {"id":"\(id)","status":"\(status)","title":"Secret é","latestVisibleMessage":{"text":"Secret"},
             "updatedAt":"2026-03-05T\(updated).000Z","archivedAt":\(archived ? "\"2026-03-05T11:00:00.000Z\"" : "null"),
             "pendingRuntimeRequest":\(asks ? #"{"id":"r","kind":"user_input","createdAt":"2026-03-05T11:58:00.000Z"}"# : "null"),
             "latestRunRequestedAt":"2026-03-05T11:50:00.000Z","latestRunCompletedAt":"2026-03-\(ended).000Z",
             "runningSubagentCount":\(agents),"lineage":{"relationshipToParent":\(parent)}}
            """
        }
        func shell(_ environment: String, _ threads: [String]) -> String {
            #"{"schemaVersion":4,"environmentId":"\#(environment)","snapshot":{"threads":[\#(threads.joined(separator: ","))]}}"#
        }
        func config(_ environment: String, _ label: String, _ more: String = "") -> String {
            #"{"environmentId":"\#(environment)","config":{"environment":{"label":"\#(label)"\#(more)},"auth":{}}}"#
        }
        func key(_ store: Cache.Bytes, _ environment: String) -> Cache.Bytes { store + [1, 36] + DesktopCache.utf16(environment) }
        let list = [
            thread("live", "running"), thread("parent", "completed", agents: 2), thread("timer", "waiting"),
            thread("ask", "running", asks: true), thread("done", "completed"), thread("old", "failed", ended: "01T11:55:00"),
            thread("idle", "idle"), thread("child", "running", parent: #""subagent""#), thread("archived", "running", archived: true),
        ]

        precondition(machines().sources(now: now).isEmpty)

        // An older table, with one value in a file of its own as Chromium does above 64 KB.
        let blobs = root.appendingPathComponent("app.indexeddb.blob/2/06")
        try fm.createDirectory(at: blobs, withIntermediateDirectories: true)
        let packed: Cache.Bytes = [255, 17, 2] + Cache.literal(Cache.text(shell(other, list), wide: true))
        try Data(packed).write(to: blobs.appendingPathComponent("6b9"))
        var entries = Cache.names
        entries.append((key(Cache.shell, own), [5] + Cache.text(shell(own, [thread("mine", "running")]))))
        entries.append((key(Cache.shell, other), [190, 12, 255, 17, 1] + Cache.varint(packed.count) + [0]))
        entries.append((key([0, 2, 7, 3], other), [0] + Cache.varint(0x6b9) + [0, 0]))
        entries.append((key(Cache.config, other), [5] + Cache.text(config(other, "Atelier"))))
        try cache.table(entries, sequence: 10)

        let linked = machines()
        func report(_ date: Date, titles: Bool = false) -> ActivityReport {
            ActivityReport(sources: linked.sources(now: date), showTitles: titles, now: date)
        }
        let first = report(now)
        precondition(first.available == ["Atelier"] && first.unavailable.isEmpty)
        precondition(first.activity == Activity(working: 1, waiting: 2, questions: 1, completed: 1, agents: 2))
        precondition(first.rows.allSatisfy { $0.item.title == nil && $0.item.threadLink == nil })
        let visible = report(now, titles: true)
        precondition(visible.rows.allSatisfy { $0.item.title == "Titre masqué" })
        precondition(visible.rows.first?.item.threadLink?.absoluteString == "t3code://threads/\(other)/ask")

        // A lost connection leaves the last list in place. Running work expires, a question does not.
        precondition(report(now.addingTimeInterval(1740)).activity == first.activity)
        let lost = report(now.addingTimeInterval(1860))
        precondition(lost.unavailable == ["Atelier"] && lost.available.isEmpty)
        precondition(lost.rows.map { $0.item.state } == [.input, .waiting, .finished])
        let local = ActivityReport(sources: [DemoSource(mood: .resting)] + linked.sources(now: now.addingTimeInterval(1860)),
                                   showTitles: false, now: now.addingTimeInterval(1860))
        precondition(local.activity?.isWorking == false && local.activity?.inputCount == 1)

        // A quiet machine with nothing running is idle, not lost. A newer log entry replaces the table.
        try cache.log([(key(Cache.shell, other), [5] + Cache.text(shell(other, [thread("timer", "waiting")])))], from: 20)
        let idle = report(now.addingTimeInterval(7200))
        precondition(idle.available == ["Atelier"] && idle.activity == Activity(waiting: 1))
        #if os(Linux)
        // Another machine's answer does not mark this machine's unread results as seen.
        var monitor = Monitor()
        monitor.local.path = "/missing/pico-test.sqlite"
        monitor.linked = machines()
        let remote = monitor.snapshot(Poll())
        precondition(remote.sources == ["Atelier"] && remote.readAt == nil)
        #endif
        let long = (0..<200).map { thread("t\($0)", "running", updated: "13:59:50") }
        try cache.log([(key(Cache.shell, other), [5] + Cache.text(shell(other, long)))], from: 30)
        precondition(report(now.addingTimeInterval(7200)).activity == Activity(working: 200))

        // Always-on servers get two hours, laptops half an hour, and an unknown machine counts as a laptop.
        let kinds: [(more: String, staysOn: Bool)] = [
            (#","platform":{"os":"linux","machine":"laptop"}"#, false),
            (#","platform":{"os":"linux","machine":"laptop"},"alwaysOn":true"#, false),
            (#","platform":{"os":"linux","machine":"desktop"}"#, false),
            (#","platform":{"os":"linux"}"#, false),
            (#","platform":{"os":"linux","machine":"server"},"alwaysOn":false"#, false),
            (#","platform":{"os":"linux","machine":"server"}"#, true),
            (#","platform":{"os":"linux","machine":"cloud"}"#, true),
            (#","platform":{"os":"darwin","machine":"mac-mini"},"alwaysOn":true"#, true),
        ]
        for kind in kinds {
            try cache.log([(key(Cache.config, other), [5] + Cache.text(config(other, "Atelier", kind.more))),
                           (key(Cache.shell, other), [5] + Cache.text(shell(other, [thread("live", "running")])))], from: 35)
            let fresh = machines()
            func silent(_ seconds: TimeInterval) -> [Bool] { fresh.sources(now: now.addingTimeInterval(seconds)).map { $0.silent } }
            precondition(fresh.sources(now: now).map { $0.name } == ["Atelier"])
            precondition(silent(1740) == [false] && silent(1860) == [!kind.staysOn], kind.more)
            precondition(silent(7140) == [!kind.staysOn] && silent(7260) == [true], kind.more)
        }

        // A question outlives the connection, but the subagents running beside it do not.
        try cache.log([(key(Cache.shell, other), [5] + Cache.text(shell(other, [thread("ask", "running", asks: true, agents: 2)])))], from: 40)
        precondition(report(now).activity == Activity(questions: 1, agents: 2) && report(now).available == ["Atelier"])
        let asking = report(now.addingTimeInterval(1860))
        precondition(asking.unavailable == ["Atelier"] && asking.rows.map { $0.item.state } == [.input])
        precondition(asking.rows.allSatisfy { $0.item.agents == 0 })

        // T3 writes while Pico reads: any cut or damaged file gives an answer or an error, never a crash.
        for name in ["000005.ldb", "000009.log"] {
            let file = cache.folder.appendingPathComponent(name)
            let whole = try Data(contentsOf: file)
            for step in 0..<150 {
                var bytes = whole
                let spot = step * whole.count / 150
                if step % 2 == 0 { bytes = whole.prefix(spot) } else { bytes[spot] = ~bytes[spot] }
                try bytes.write(to: file)
                _ = try? DesktopCache(folder: cache.folder).documents()
            }
            try whole.write(to: file)
        }
        precondition(machines().sources(now: now).count == 1)

        // An unreadable cache keeps the last result for a minute, then leaves this machine on its own.
        try Data([1, 2, 3]).write(to: cache.folder.appendingPathComponent("000005.ldb"))
        precondition(linked.sources(now: now.addingTimeInterval(1890)).count == 1)
        precondition(linked.sources(now: now.addingTimeInterval(1960)).isEmpty)
        precondition((try? DesktopCache.snappy([11, 8, 97, 98, 99, 17, 3])) == Array("abcabcabcab".utf8))
        precondition((try? DesktopCache.snappy([11, 8, 97, 98, 99, 17, 9])) == nil)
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
        var fox = PetAnimation()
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

    static func moments() {
        var clock = LifeMoments()
        func sample(_ seconds: Double, _ mood: Mood, _ hour: Int, available: Bool = true,
                    roll: Int = 30, busy: Bool = false) -> Gesture? {
            clock.due(after: seconds, mood: mood, working: busy || mood == .working,
                      available: available, hour: hour, roll: roll)
        }
        precondition(sample(60, .resting, 8) == nil)
        precondition(sample(91, .resting, 8, available: false) == nil)
        precondition(sample(91, .waiting, 8) == nil)
        precondition(sample(91, .working, 8) == .coffee)
        precondition(sample(92, .working, 12) == nil)
        for (i, pair) in [(5, Gesture.yawn), (6,.coffee), (11,.coffee), (12,.sandwich),
                          (13,.stretch), (14,.tea), (17,.tea), (18,.yawn), (21,.yawn),
                          (22,.yawn), (0,.yawn)].enumerated() {
            precondition(sample(Double(i+1) * 500, .resting, pair.0) == pair.1)
        }
        precondition(sample(6000, .resting, 9, roll: 0) == .tail)
        precondition(sample(6500, .working, 9, roll: 90) == .stretch)
        precondition(sample(7000, .resting, 21, roll: 80) == .stretch)
        precondition(sample(7500, .resting, 22, roll: 80) == .yawn)
        precondition(sample(8000, .resting, 13) == .sandwich)
        clock.enterDemo()
        precondition(sample(8010, .resting, 13) == nil)
        precondition(sample(8400, .resting, 13) == .stretch)
        precondition(sample(8420, .working, 13) == nil)
        clock.enterDemo()
        precondition(sample(10000, .happy, 14) == nil)
        for hour in 0..<24 {
            precondition(LifeMoments.nightcap(hour: hour, mood: .resting) == (hour >= 22 || hour < 6))
            precondition(!LifeMoments.nightcap(hour: hour, mood: .working))
        }
        clock = LifeMoments()
        precondition(sample(0, .working, 10) == nil)
        precondition(sample(1499, .happy, 10) == nil)
        precondition(sample(1500, .working, 10, available: false) == nil)
        precondition(sample(3000, .happy, 10, busy: true) == nil)
        precondition(sample(3003, .happy, 10, available: false) == nil)
        precondition(sample(3006, .happy, 10) == .dance)
        precondition(sample(3007, .happy, 10) == nil)
        precondition(sample(3010, .resting, 11) == nil)
        precondition(sample(3020, .working, 11) == nil)
        precondition(sample(4600, .offline, 11) == nil)
        precondition(sample(4603, .happy, 11) == nil)
        precondition(sample(5000, .working, 11, available: false) == nil)
        precondition(sample(6500, .happy, 11, available: false) == nil)
        precondition(sample(6503, .waiting, 11) == nil)
        precondition(sample(6505, .happy, 11) == nil)
        precondition(sample(7000, .working, 11, available: false) == nil)
        precondition(sample(8600, .happy, 11, available: false) == nil)
        clock.enterDemo()
        precondition(sample(8604, .happy, 11) == nil)

        for (part, amount) in [(0.21, 0.0), (0.295, 0.5), (0.38, 1.0), (0.59, 1.0), (0.73, 0.0)] {
            var pose = Pose(.working, at: 0)
            let base = pose.nod
            Gesture.coffee.apply(to: &pose, elapsed: part * Gesture.coffee.duration)
            precondition(abs(pose.sip - amount) < 0.0001)
            precondition(abs(pose.nod - base - 3 * amount) < 0.0001)
        }
    }

    static func gesturesAndPosition() {
        precondition(Gesture.touch(x: 0.18, y: 0.2) == .ear(right: false))
        precondition(Gesture.touch(x: 0.61, y: 0.2) == .ear(right: true))
        precondition(Gesture.touch(x: 0.43, y: 0.52) == .nose)
        precondition(Gesture.touch(x: 0.88, y: 0.75) == .tail)
        #if canImport(AppKit)
        let screen = NSRect(x: 0, y: 25, width: 900, height: 600)
        let other = NSRect(x: -900, y: 25, width: 900, height: 600)
        let pet = NSRect(x: -300, y: 70, width: 120, height: 108)
        precondition(Placement.fit(pet, screens: [screen, other]) == pet.origin)
        precondition(Placement.fit(pet, screens: [screen]) == nil)
        precondition(Placement.fit(pet.offsetBy(dx: 1150, dy: -60), screens: [screen]) == NSPoint(x:780,y:25))
        #endif
    }

    #if canImport(AppKit)
    @MainActor static func rendering() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        func pixels(_ image: CGImage) -> Data { image.dataProvider!.data! as Data }
        var pictures = Set<Data>()
        for mascot in Mascot.allCases {
            for mood in Mood.allCases {
                let sprite = Sprite(mascot: mascot, mood: mood, count: 0)
                let samples = [0.30, 0.62, 1.28, 1.76, 2.55, 3.1].map { pixels(sprite.image(Pose(mood, at: $0))) }
                precondition(Set(samples).count >= 5, "Static gesture for \(mood)")
                pictures.insert(samples[1])
                var animation = PetAnimation()
                animation.change(to: mood, at: 0)
                let still = [3.4,4.65].map { pixels(sprite.image(animation.sample(at: $0, reducedMotion: true))) }
                precondition(still[0] == still[1])
            }
            func badge(_ count: Int) -> Data {
                pixels(Sprite(mascot: mascot, mood: .waiting, count: count).image(Pose(.waiting, at: 1)))
            }
            precondition(Set([1, 2, 12, 100].map(badge)).count == 4)
            precondition(badge(100) == badge(101))
            let sleeping = Pose(.resting, at: 1)
            let withHat = Sprite(mascot: mascot, mood: .resting, count: 0, nightcap: true)
            let withoutHat = Sprite(mascot: mascot, mood: .resting, count: 0)
            precondition(pixels(withHat.image(sleeping)) != pixels(withoutHat.image(sleeping)))
            let actions: [Gesture] = [.ear(right:false), .ear(right:true), .nose, .tail, .lift, .land,
                                      .stretch, .yawn, .coffee, .tea, .sandwich, .dance]
            for action in actions {
                let sprite = Sprite(mascot: mascot, mood: .resting, count: 0)
                let samples = (0...10).map { i in
                    var pose = Pose(.resting, at: 0)
                    action.apply(to: &pose, elapsed: action.duration * Double(i)/10)
                    return pixels(sprite.image(pose))
                }
                precondition(Set(samples).count >= 4, "Missing gesture for \(action)")
            }
        }
        precondition(pictures.count == 2 * Mood.allCases.count)
        let view = PetView(frame: NSRect(x:0,y:0,width:120,height:108))
        let panel = NSPanel(contentRect:view.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.contentView = view
        var clicks = 0, shortcuts = 0, options = 0, drops = 0
        view.onClick = { clicks += 1 }
        view.onOptionClick = { shortcuts += 1 }
        view.onOptions = { options += 1 }
        view.onDrop = { drops += 1 }
        func event(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = [], x: CGFloat = 40) -> NSEvent {
            NSEvent.mouseEvent(with:type, location:NSPoint(x:x,y:45), modifierFlags:flags, timestamp:0,
                               windowNumber:panel.windowNumber, context:nil, eventNumber:1, clickCount:1, pressure:1)!
        }
        view.mouseDown(with: event(.leftMouseDown, .option))
        view.mouseUp(with: event(.leftMouseUp))
        precondition(shortcuts == 1 && clicks == 0)
        view.mouseDown(with: event(.leftMouseDown, .option))
        view.mouseDragged(with: event(.leftMouseDragged, .option, x: 52))
        view.mouseUp(with: event(.leftMouseUp, .option))
        view.mouseDown(with: event(.leftMouseDown, [.control, .option]))
        view.mouseUp(with: event(.leftMouseUp))
        view.mouseDown(with: event(.leftMouseDown))
        view.mouseUp(with: event(.leftMouseUp))
        precondition(shortcuts == 1 && clicks == 1 && options == 1 && drops == 1)
        var refused = false
        T3Destination.thread(URL(string: "https://example.com")!).open { refused = !$0 }
        precondition(refused)
        view.configure(visible:true,reducedMotion:false)
        let working = Sprite(mascot:.moka,mood:.working,count:0)
        view.display(working,at:ProcessInfo.processInfo.systemUptime)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))
        let layer = view.layer!.sublayers!.first!
        let loop = layer.animation(forKey:"cycle") as? CAKeyframeAnimation
        precondition(loop?.values?.count == 96 && loop?.duration == 4 && !layer.isHidden)
        view.display(working,at:ProcessInfo.processInfo.systemUptime)
        precondition(layer.animation(forKey:"cycle") != nil)
        view.play(.nose)
        precondition(layer.isHidden && !view.canPlay)
        view.configure(visible:true,reducedMotion:true)
        precondition(layer.animationKeys() == nil && !view.canPlay)
        view.configure(visible:true,reducedMotion:false)
        view.configure(visible:false,reducedMotion:false)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
        precondition(!panel.isVisible && layer.animationKeys() == nil)
    }
    #endif
}

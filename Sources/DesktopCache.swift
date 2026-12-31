import Foundation

// T3 Code's desktop app keeps the last thread list of every connected machine in
// Chromium's IndexedDB. This reads that copy without opening, locking or changing
// the database. Everything here is an internal format: any surprise throws, and
// the caller falls back to the local machine only.
struct DesktopCache {
    enum Failure: Error { case unreadable }
    typealias Bytes = [UInt8]

    static let folder: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        #if os(Linux)
        let support = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? home.appendingPathComponent(".config")
        #else
        let support = home.appendingPathComponent("Library/Application Support")
        #endif
        return support.appendingPathComponent("t3code-v2/IndexedDB/t3code_app_0.indexeddb.leveldb")
    }()

    var folder = Self.folder

    // JSON documents of the two stores Pico needs, one per machine.
    func documents() throws -> (threads: [Data], machines: [Data]) {
        let names = try scan([[0, 0, 0, 0, 201]])
        guard let database = names.first(where: { $0.key.suffix(50).elementsEqual(Self.utf16("t3code:connection-runtime")) })?.value.first,
              database > 0, database < 128 else { throw Failure.unreadable }
        let stores = try scan([[0, database, 0, 0, 50]])
        func store(_ name: String) throws -> UInt8 {
            // Metadata key: prefix, store number, then 0 for "name".
            guard let id = stores.first(where: { $0.key.count == 7 && $0.key[6] == 0 && $0.value == Self.utf16(name) })?.key[5],
                  id > 0, id < 128 else { throw Failure.unreadable }
            return id
        }
        let shell = try store("shell"), config = try store("server-config")
        // Index 1 holds the values, index 3 the list of files for oversized values.
        let rows = try scan([[0, database, shell, 1], [0, database, shell, 3],
                             [0, database, config, 1], [0, database, config, 3]])
        func values(_ store: UInt8) throws -> [Data] {
            try rows.filter { $0.key[2] == store && $0.key[3] == 1 }.map { key, value in
                var blob = key
                blob[3] = 3
                return try json(value, database: database, files: rows[blob])
            }
        }
        return (try values(shell), try values(config))
    }

    // MARK: Blink values

    private func json(_ value: Bytes, database: UInt8, files: Bytes?) throws -> Data {
        var reader = Reader(value)
        _ = try reader.varint()
        var bytes = try reader.rest()
        if bytes.starts(with: [0xff, 0x11, 1]) {
            // Chromium moves values above 64 KB to a file of their own.
            guard let files else { throw Failure.unreadable }
            bytes = try Bytes(Data(contentsOf: blob(files, database: database)))
        }
        if bytes.starts(with: [0xff, 0x11, 2]) { bytes = try Self.snappy(Bytes(bytes.dropFirst(3))) }
        var text = Reader(bytes)
        guard try text.byte() == 0xff else { throw Failure.unreadable }
        _ = try text.varint()
        if text.peek == 0xfe { _ = try text.take(13) }
        guard try text.byte() == 0xff else { throw Failure.unreadable }
        _ = try text.varint()
        while text.peek == 0 { _ = try text.byte() }
        let tag = try text.byte()
        let content = Data(try text.take(try text.varint()))
        let encoding: String.Encoding
        switch tag {
        case UInt8(ascii: "\""): encoding = .isoLatin1
        case UInt8(ascii: "c"): encoding = .utf16LittleEndian
        default: throw Failure.unreadable
        }
        guard let string = String(data: content, encoding: encoding) else { throw Failure.unreadable }
        return Data(string.utf8)
    }

    private func blob(_ entry: Bytes, database: UInt8) throws -> URL {
        var reader = Reader(entry)
        guard try reader.byte() == 0 else { throw Failure.unreadable }
        let number = try reader.varint()
        let name = folder.lastPathComponent.replacingOccurrences(of: ".leveldb", with: ".blob")
        return folder.deletingLastPathComponent().appendingPathComponent(name)
            .appendingPathComponent(String(database, radix: 16))
            .appendingPathComponent(String(format: "%02x", (number >> 8) & 0xff))
            .appendingPathComponent(String(number, radix: 16))
    }

    static func utf16(_ name: String) -> Bytes {
        name.utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xff)] }
    }

    // MARK: LevelDB

    private func scan(_ prefixes: [Bytes]) throws -> [Bytes: Bytes] {
        var found: [Bytes: (order: UInt64, value: Bytes?)] = [:]
        func keep(_ key: Bytes, _ order: UInt64, _ value: @autoclosure () -> Bytes?) {
            guard prefixes.contains(where: key.starts(with:)) else { return }
            if let old = found[key], old.order >= order { return }
            found[key] = (order, value())
        }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "ldb" {
            try Self.table(Data(contentsOf: file, options: .alwaysMapped), prefixes: prefixes, keep: keep)
        }
        for file in files where file.pathExtension == "log" {
            Self.log(Bytes(try Data(contentsOf: file)), keep: keep)
        }
        return found.compactMapValues { $0.value }
    }

    private typealias Keep = (Bytes, UInt64, @autoclosure () -> Bytes?) -> Void

    private static func table(_ file: Data, prefixes: [Bytes], keep: Keep) throws {
        guard file.count >= 48 else { throw Failure.unreadable }
        var footer = Reader(Bytes(file.suffix(48)))
        _ = try footer.varint(); _ = try footer.varint()
        let index = try block(file, at: footer.varint(), size: footer.varint())
        var previous = Bytes(repeating: 0, count: 4)
        try entries(index) { key, handle in
            // An index key is the last one of its block, so most blocks can be skipped unread.
            let last = Bytes(key.prefix(4))
            defer { previous = last }
            guard prefixes.contains(where: { prefix in
                let wanted = prefix.prefix(4)
                return !wanted.lexicographicallyPrecedes(previous) && !last.lexicographicallyPrecedes(wanted)
            }) else { return }
            var place = Reader(handle)
            try entries(block(file, at: place.varint(), size: place.varint())) { key, value in
                guard key.count >= 8 else { throw Failure.unreadable }
                let trailer = key.suffix(8).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
                keep(Bytes(key.dropLast(8)), trailer >> 8, trailer & 0xff == 1 ? value : nil)
            }
        }
    }

    private static func block(_ file: Data, at offset: Int, size: Int) throws -> Bytes {
        guard offset >= 0, size >= 0, offset < file.count, size < file.count - offset else { throw Failure.unreadable }
        let start = file.startIndex + offset
        let bytes = Bytes(file[start..<start + size])
        switch file[start + size] {
        case 0: return bytes
        case 1: return try snappy(bytes)
        default: throw Failure.unreadable
        }
    }

    private static func entries(_ block: Bytes, _ body: (Bytes, Bytes) throws -> Void) throws {
        guard block.count >= 4 else { throw Failure.unreadable }
        let restarts = block.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        let end = block.count - 4 - 4 * restarts
        guard end >= 0 else { throw Failure.unreadable }
        var reader = Reader(block, end: end)
        var key = Bytes()
        while !reader.isAtEnd {
            let shared = try reader.varint(), added = try reader.varint(), size = try reader.varint()
            guard shared <= key.count else { throw Failure.unreadable }
            key = try Bytes(key.prefix(shared)) + reader.take(added)
            try body(key, reader.take(size))
        }
    }

    // T3 may be appending to this file, so an unfinished record simply ends the read.
    private static func log(_ file: Bytes, keep: Keep) {
        var record = Bytes()
        var offset = 0
        while offset + 7 <= file.count {
            let left = 32768 - offset % 32768
            if left < 7 { offset += left; continue }
            let size = Int(file[offset + 4]) | Int(file[offset + 5]) << 8
            let type = file[offset + 6]
            guard type >= 1, type <= 4, offset + 7 + size <= file.count else { return }
            if type <= 2 { record.removeAll(keepingCapacity: true) }
            record += file[offset + 7..<offset + 7 + size]
            offset += 7 + size
            if type == 1 || type == 4 { try? batch(record, keep: keep) }
        }
    }

    private static func batch(_ record: Bytes, keep: Keep) throws {
        var reader = Reader(record)
        let first = try reader.take(8).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        let count = try reader.take(4).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        for step in 0..<count {
            let type = try reader.byte()
            let key = try reader.take(try reader.varint())
            let value = type == 1 ? try reader.take(try reader.varint()) : nil
            keep(key, first &+ step, value)
        }
    }

    static func snappy(_ input: Bytes) throws -> Bytes {
        var reader = Reader(input)
        let size = try reader.varint()
        guard size <= 64 << 20 else { throw Failure.unreadable }
        var output = Bytes()
        output.reserveCapacity(size)
        while !reader.isAtEnd {
            let tag = Int(try reader.byte())
            if tag & 3 == 0 {
                var length = tag >> 2
                if length >= 60 { length = try reader.little(length - 59) }
                output += try reader.take(length + 1)
            } else {
                let length = tag & 3 == 1 ? (tag >> 2 & 7) + 4 : (tag >> 2) + 1
                let offset = tag & 3 == 1 ? (tag >> 5) << 8 | Int(try reader.byte()) : try reader.little(tag & 3 == 2 ? 2 : 4)
                guard offset > 0, offset <= output.count, output.count + length <= size else { throw Failure.unreadable }
                for _ in 0..<length { output.append(output[output.count - offset]) }
            }
        }
        guard output.count == size else { throw Failure.unreadable }
        return output
    }

    // Every read is checked: a damaged file must never take the mascot down.
    private struct Reader {
        private let bytes: Bytes
        private let end: Int
        private var offset = 0

        init(_ bytes: Bytes, end: Int? = nil) {
            self.bytes = bytes
            self.end = end ?? bytes.count
        }

        var isAtEnd: Bool { offset >= end }
        var peek: UInt8? { offset < end ? bytes[offset] : nil }

        mutating func byte() throws -> UInt8 {
            guard offset < end else { throw Failure.unreadable }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func take(_ count: Int) throws -> Bytes {
            guard count >= 0, count <= end - offset else { throw Failure.unreadable }
            defer { offset += count }
            return Bytes(bytes[offset..<offset + count])
        }

        mutating func rest() throws -> Bytes { try take(end - offset) }

        mutating func little(_ count: Int) throws -> Int {
            try take(count).reversed().reduce(0) { $0 << 8 | Int($1) }
        }

        mutating func varint() throws -> Int {
            var result = 0
            for shift in stride(from: 0, to: 35, by: 7) {
                let next = Int(try byte())
                result |= (next & 127) << shift
                if next < 128 { return result }
            }
            throw Failure.unreadable
        }
    }
}

import Foundation
import SQLite3

struct InventoryStamp {
    let date: Date
    let recursive: Bool
    let hidden: Bool
}

private final class Database {
    let handle: OpaquePointer

    init(_ url: URL, flags: Int32) throws {
        var connection: OpaquePointer?
        guard let directory = realpath(url.deletingLastPathComponent().path, nil) else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { free(directory) }
        let path = String(cString: directory) + "/" + url.lastPathComponent
        let code = sqlite3_open_v2(path, &connection, flags | SQLITE_OPEN_NOFOLLOW, nil)
        guard code == SQLITE_OK, let connection else {
            let message = String(cString: sqlite3_errmsg(connection))
            sqlite3_close(connection)
            throw NSError(domain: "SQLite", code: Int(code), userInfo: [NSLocalizedDescriptionKey: message])
        }
        handle = connection
        sqlite3_busy_timeout(handle, 2000)
    }

    deinit { sqlite3_close(handle) }

    func check(_ code: Int32) throws {
        guard code == SQLITE_OK else {
            throw NSError(domain: "SQLite", code: Int(code), userInfo: [
                NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(handle))
            ])
        }
    }

    func execute(_ sql: String) throws {
        try check(sqlite3_exec(handle, sql, nil, nil, nil))
    }

    func statement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var stmt: OpaquePointer?
        try check(sqlite3_prepare_v2(handle, sql, -1, &stmt, nil))
        guard let stmt else { throw CocoaError(.fileReadCorruptFile) }
        defer { sqlite3_finalize(stmt) }
        return try body(stmt)
    }

    func ownsInventory() throws -> Bool {
        try statement("PRAGMA application_id") {
            sqlite3_step($0) == SQLITE_ROW && sqlite3_column_int($0, 0) == 0x444c4d31
        }
    }
}

enum InventoryStore {
    static let filename = ".dirlist.sqlite"

    private static let storeNames: Set<String> = [filename, filename + "-journal", filename + "-wal", filename + "-shm"]

    static func isStoreFile(_ name: String) -> Bool {
        guard name.hasPrefix(".") else { return false }
        let base = name.hasPrefix("._.") ? String(name.dropFirst(2)) : name
        if storeNames.contains(base) { return true }
        let prefix = ".dirlist-stage-"
        guard base.hasPrefix(prefix) else { return false }
        let suffix = base.dropFirst(prefix.count)
        let id = suffix.hasSuffix("-journal") ? suffix.dropLast(8) : suffix
        return UUID(uuidString: String(id)) != nil
    }

    static func load(from folder: URL) throws -> ScanResult? {
        let url = folder.appendingPathComponent(filename)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let db = try Database(url, flags: SQLITE_OPEN_READONLY)
        try db.execute("BEGIN")
        guard try db.ownsInventory() else { throw CocoaError(.fileReadCorruptFile) }
        var result = ScanResult()
        result.cached = try db.statement("SELECT scanned, recursive, hidden FROM inventory WHERE id=1") { stmt in
            guard sqlite3_step(stmt) == SQLITE_ROW else { throw CocoaError(.fileReadCorruptFile) }
            return InventoryStamp(date: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 0)),
                                  recursive: sqlite3_column_int(stmt, 1) != 0, hidden: sqlite3_column_int(stmt, 2) != 0)
        }
        try db.statement("SELECT id,parent,name,dir,size,modified FROM entries ORDER BY id") { stmt in
            var code = sqlite3_step(stmt)
            while code == SQLITE_ROW {
                try Task.checkCancellation()
                let parentID = sqlite3_column_int64(stmt, 1)
                guard sqlite3_column_int64(stmt, 0) == Int64(result.items.count + 1),
                      parentID >= 0, parentID <= result.items.count, let bytes = sqlite3_column_text(stmt, 2) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let name = String(cString: bytes)
                guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { throw CocoaError(.fileReadCorruptFile) }
                let parent = parentID == 0 ? nil : result.items[Int(parentID)-1]
                guard parent?.isDirectory != false else { throw CocoaError(.fileReadCorruptFile) }
                let dir = sqlite3_column_int(stmt, 3) != 0
                let item = InventoryItem(url: (parent?.url ?? folder).appendingPathComponent(name, isDirectory: dir),
                                         size: sqlite3_column_type(stmt, 4) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(stmt, 4)),
                                         modified: sqlite3_column_type(stmt, 5) == SQLITE_NULL ? nil : Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)),
                                         isDirectory: dir)
                result.items.append(item)
                if let parent { parent.addChild(item) } else { result.roots.append(item) }
                code = sqlite3_step(stmt)
            }
            if code != SQLITE_DONE { try db.check(code) }
        }
        return result
    }

    static func save(_ result: ScanResult, to folder: URL, stamp: InventoryStamp) throws {
        guard result.issues.isEmpty else { return }
        let target = folder.appendingPathComponent(filename)
        let creating = !FileManager.default.fileExists(atPath: target.path)
        let staging = folder.appendingPathComponent(".dirlist-stage-" + UUID().uuidString)
        let url = creating ? staging : target
        defer { if creating { try? FileManager.default.removeItem(at: staging) } }
        try write(result, at: url, creating: creating, stamp: stamp)
        if creating {
            try Task.checkCancellation()
            try FileManager.default.moveItem(at: staging, to: target)
        }
    }

    private static func write(_ result: ScanResult, at url: URL, creating: Bool, stamp: InventoryStamp) throws {
        let db = try Database(url, flags: creating ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READWRITE)
        try db.execute("BEGIN IMMEDIATE")
        if creating {
            try db.execute("""
                PRAGMA application_id = 0x444c4d31;
                CREATE TABLE inventory(id INTEGER PRIMARY KEY, scanned REAL, recursive INTEGER, hidden INTEGER);
                CREATE TABLE entries(id INTEGER PRIMARY KEY,parent INTEGER,name TEXT,dir INTEGER,size INTEGER,modified REAL);
                """)
        } else {
            guard try db.ownsInventory() else { throw CocoaError(.fileWriteUnknown) }
            let newer = try db.statement("SELECT scanned FROM inventory WHERE id=1") {
                sqlite3_step($0) == SQLITE_ROW && sqlite3_column_double($0, 0) > stamp.date.timeIntervalSince1970
            }
            if newer { return }
            try db.execute("DELETE FROM entries")
        }
        try db.statement("INSERT OR REPLACE INTO inventory VALUES(1,?,?,?)") { stmt in
            try db.check(sqlite3_bind_double(stmt, 1, stamp.date.timeIntervalSince1970))
            try db.check(sqlite3_bind_int(stmt, 2, stamp.recursive ? 1 : 0))
            try db.check(sqlite3_bind_int(stmt, 3, stamp.hidden ? 1 : 0))
            let code = sqlite3_step(stmt)
            if code != SQLITE_DONE { try db.check(code) }
        }
        try db.statement("INSERT INTO entries VALUES(?,?,?,?,?,?)") { stmt in
            var id: Int64 = 0
            func insert(_ item: InventoryItem, parent: Int64) throws {
                try Task.checkCancellation()
                id += 1
                let rowID = id
                try db.check(sqlite3_bind_int64(stmt, 1, rowID))
                try db.check(sqlite3_bind_int64(stmt, 2, parent))
                try db.check(sqlite3_bind_text(stmt, 3, item.name, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)))
                try db.check(sqlite3_bind_int(stmt, 4, item.isDirectory ? 1 : 0))
                if let size = item.size { try db.check(sqlite3_bind_int64(stmt, 5, Int64(size))) }
                if let date = item.modified { try db.check(sqlite3_bind_double(stmt, 6, date.timeIntervalSince1970)) }
                let code = sqlite3_step(stmt)
                if code != SQLITE_DONE { try db.check(code) }
                try db.check(sqlite3_reset(stmt))
                try db.check(sqlite3_clear_bindings(stmt))
                for child in item.children ?? [] { try insert(child, parent: rowID) }
            }
            for root in result.roots { try insert(root, parent: 0) }
        }
        try Task.checkCancellation()
        try db.execute("COMMIT")
    }
}

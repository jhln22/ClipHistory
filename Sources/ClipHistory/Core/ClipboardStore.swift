import Foundation
import SQLite3
import CryptoKit

/// SQLite-backed persistent clipboard history with an LRU-style cap.
///
/// Layout: `~/Library/Application Support/io.github.jhln22.ClipHistory/store.sqlite`
/// One table `items(id, kind, text, blob, thumb, hash, created_at)`.
/// - `blob`  : full payload for images (PNG); nil for text/file.
/// - `thumb` : small PNG thumbnail for images; nil otherwise.
/// - `hash`  : SHA-256 of the content, used to dedupe / move-to-top.
final class ClipboardStore {
    private var db: OpaquePointer?
    private var cap: Int

    // SQLite wants SQLITE_TRANSIENT so it copies bound text/blob buffers.
    private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    let databaseURL: URL

    init(cap: Int = 200, directory: URL? = nil) {
        self.cap = max(1, cap)
        let dir = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("io.github.jhln22.ClipHistory", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        databaseURL = dir.appendingPathComponent("store.sqlite")
        let path = databaseURL.path

        if sqlite3_open(path, &db) != SQLITE_OK {
            NSLog("ClipHistory: failed to open DB at \(path)")
        }
        sqlite3_busy_timeout(db, 80)
        exec("""
            CREATE TABLE IF NOT EXISTS items (
                id         INTEGER PRIMARY KEY AUTOINCREMENT,
                kind       TEXT    NOT NULL,
                text       TEXT,
                blob       BLOB,
                thumb      BLOB,
                hash       TEXT    NOT NULL,
                created_at REAL    NOT NULL,
                pinned     INTEGER NOT NULL DEFAULT 0
            );
            """)
        exec("CREATE INDEX IF NOT EXISTS idx_hash ON items(hash);")
        migrate()
    }

    /// Schema upgrades for databases created by earlier versions.
    private func migrate() {
        var hasPinned = false
        if let stmt = prepare("PRAGMA table_info(items);") {
            while sqlite3_step(stmt) == SQLITE_ROW {
                if Self.columnText(stmt, 1) == "pinned" { hasPinned = true }
            }
            sqlite3_finalize(stmt)
        }
        if !hasPinned {
            exec("ALTER TABLE items ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0;")
        }
    }

    deinit { sqlite3_close(db) }

    // MARK: - Writes

    private func transaction(_ changes: () -> Bool) -> Bool {
        guard exec("BEGIN IMMEDIATE") else { return false }
        guard changes(), exec("COMMIT") else {
            exec("ROLLBACK")
            return false
        }
        return true
    }

    @discardableResult
    func insert(kind: ClipKind, text: String?, blob: Data?, thumb: Data?) -> Bool {
        let hash = Self.contentHash(kind: kind, text: text, blob: blob)
        let now = Date().timeIntervalSince1970
        return transaction {
            guard let update = prepare("UPDATE items SET created_at=? WHERE hash=?") else { return false }
            defer { sqlite3_finalize(update) }
            sqlite3_bind_double(update, 1, now)
            bindText(update, 2, hash)
            guard sqlite3_step(update) == SQLITE_DONE else { return false }
            if sqlite3_changes(db) == 0 {
                guard let stmt = prepare("INSERT INTO items(kind,text,blob,thumb,hash,created_at) VALUES(?,?,?,?,?,?)") else { return false }
                defer { sqlite3_finalize(stmt) }
                bindText(stmt, 1, kind.rawValue)
                if let text { bindText(stmt, 2, text) }
                if let blob { bindBlob(stmt, 3, blob) }
                if let thumb { bindBlob(stmt, 4, thumb) }
                bindText(stmt, 5, hash)
                sqlite3_bind_double(stmt, 6, now)
                guard sqlite3_step(stmt) == SQLITE_DONE else { return false }
            }
            return enforceCap(cap)
        }
    }

    func setPinned(id: Int64, pinned: Bool) -> Bool {
        transaction {
            // An unpinned item joins the front of the ordinary list.
            guard let stmt = prepare("UPDATE items SET pinned=?, created_at=CASE WHEN ?=0 THEN ? ELSE created_at END WHERE id=?") else { return false }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, pinned ? 1 : 0)
            sqlite3_bind_int(stmt, 2, pinned ? 1 : 0)
            sqlite3_bind_double(stmt, 3, Date().timeIntervalSince1970)
            sqlite3_bind_int64(stmt, 4, id)
            return sqlite3_step(stmt) == SQLITE_DONE && sqlite3_changes(db) == 1 && enforceCap(cap)
        }
    }

    func setCap(_ newCap: Int) -> Bool {
        let value = max(1, newCap)
        guard value != cap else { return true }
        guard enforceCap(value) else { return false }
        cap = value
        return true
    }

    func delete(id: Int64) -> Bool {
        exec("DELETE FROM items WHERE id=\(id)") && sqlite3_changes(db) == 1
    }

    func clear(includingPinned: Bool) -> Bool {
        exec(includingPinned ? "DELETE FROM items" : "DELETE FROM items WHERE pinned=0")
    }

    private func enforceCap(_ limit: Int) -> Bool {
        exec("DELETE FROM items WHERE id IN (SELECT id FROM items WHERE pinned=0 ORDER BY created_at DESC,id DESC LIMIT -1 OFFSET \(limit))")
    }

    // Keep only stable IDs for navigation. Search streams one full value at a
    // time on a separate read-only connection, never retaining the result text.
    static func ids(at url: URL, query: String, cancelled: () -> Bool = { false }) -> [Int64]? {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        sqlite3_busy_timeout(handle, 80)
        let needle = query.lowercased()
        let columns = "id"
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(handle, "SELECT \(columns) FROM items ORDER BY pinned DESC,created_at DESC,id DESC", -1, &statement, nil) == SQLITE_OK else { return nil }
        var ids = [Int64]()
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            ids.append(sqlite3_column_int64(statement, 0))
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { return nil }
        guard !needle.isEmpty else { return ids }

        // Reset between rows so a long search does not block clipboard writes.
        var read: OpaquePointer?
        defer { sqlite3_finalize(read) }
        guard sqlite3_prepare_v2(handle, "SELECT coalesce(text,kind) FROM items WHERE id=?", -1, &read, nil) == SQLITE_OK else { return nil }
        var result = [Int64]()
        for id in ids {
            if cancelled() { return nil }
            sqlite3_bind_int64(read, 1, id)
            let step = sqlite3_step(read)
            if step == SQLITE_ROW {
                if Self.columnText(read, 0)?.lowercased().contains(needle) == true { result.append(id) }
            } else if step != SQLITE_DONE { return nil }
            sqlite3_reset(read)
        }
        return result
    }

    func pinnedIDs() -> Set<Int64> {
        guard let stmt = prepare("SELECT id FROM items WHERE pinned = 1") else { return [] }
        defer { sqlite3_finalize(stmt) }
        var result = Set<Int64>()
        while sqlite3_step(stmt) == SQLITE_ROW { result.insert(sqlite3_column_int64(stmt, 0)) }
        return result
    }

    func previews(_ ids: ArraySlice<Int64>) -> [ClipItem]? {
        guard !ids.isEmpty else { return [] }
        let keys = ids.map(String.init).joined(separator: ",")
        guard let stmt = prepare("SELECT id,kind,substr(text,1,240),thumb,created_at,pinned FROM items WHERE id IN (\(keys))") else { return nil }
        defer { sqlite3_finalize(stmt) }
        var rows = [Int64: ClipItem]()
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                let item = row(stmt)
                rows[item.id] = item
            case SQLITE_DONE: return ids.compactMap { rows[$0] }
            default: return nil
            }
        }
    }

    func item(id: Int64) -> ClipItem? {
        guard let stmt = prepare("SELECT id,kind,text,thumb,created_at,pinned FROM items WHERE id=\(id)") else { return nil }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? row(stmt) : nil
    }

    private func row(_ stmt: OpaquePointer) -> ClipItem {
        ClipItem(id: sqlite3_column_int64(stmt, 0),
                 kind: ClipKind(rawValue: Self.columnText(stmt, 1) ?? "") ?? .text,
                 text: Self.columnText(stmt, 2), thumb: columnBlob(stmt, 3),
                 createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4)),
                 pinned: sqlite3_column_int(stmt, 5) != 0)
    }

    /// The full payload (PNG) for an image item, loaded lazily at paste time.
    func fullData(for id: Int64) -> Data? {
        guard let stmt = prepare("SELECT blob FROM items WHERE id = ?;") else { return nil }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, id)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return columnBlob(stmt, 0)
    }

    // MARK: - Hashing

    static func contentHash(kind: ClipKind, text: String?, blob: Data?) -> String {
        let data: Data
        switch kind {
        case .image: data = blob ?? Data()
        case .text, .file: data = Data((text ?? "").utf8)
        }
        let digest = SHA256.hash(data: data)
        return kind.rawValue + ":" + digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - SQLite helpers

    @discardableResult
    private func exec(_ sql: String) -> Bool {
        var err: UnsafeMutablePointer<CChar>?
        let ok = sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK
        if let err {
            NSLog("ClipHistory SQL error: \(String(cString: err))")
            sqlite3_free(err)
        }
        return ok
    }

    private func prepare(_ sql: String) -> OpaquePointer? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            NSLog("ClipHistory: prepare failed for \(sql)")
            return nil
        }
        return stmt
    }

    private func bindText(_ stmt: OpaquePointer?, _ idx: Int32, _ value: String) {
        sqlite3_bind_text(stmt, idx, value, Int32(value.utf8.count), SQLITE_TRANSIENT)
    }

    private func bindBlob(_ stmt: OpaquePointer?, _ idx: Int32, _ value: Data) {
        value.withUnsafeBytes { raw in
            _ = sqlite3_bind_blob(stmt, idx, raw.baseAddress, Int32(value.count), SQLITE_TRANSIENT)
        }
    }

    private static func columnText(_ stmt: OpaquePointer?, _ idx: Int32) -> String? {
        guard let c = sqlite3_column_text(stmt, idx) else { return nil }
        return String(decoding: UnsafeBufferPointer(start: c, count: Int(sqlite3_column_bytes(stmt, idx))), as: UTF8.self)
    }

    private func columnBlob(_ stmt: OpaquePointer?, _ idx: Int32) -> Data? {
        guard let bytes = sqlite3_column_blob(stmt, idx) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, idx))
        guard count > 0 else { return nil }
        return Data(bytes: bytes, count: count)
    }
}

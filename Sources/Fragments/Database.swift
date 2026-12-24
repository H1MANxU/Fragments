import Foundation
import SQLite3

// One atomic snapshot keeps the active layout and the parked layouts in sync.
enum Database {
    static let file = Storage.root.appendingPathComponent("desktop-v3.sqlite")
    private static func perform<T>(_ url: URL, _ body:(OpaquePointer) throws -> T) throws -> T {
        var handle: OpaquePointer?
        let rc = sqlite3_open(url.path,&handle)
        defer { sqlite3_close(handle) }
        guard rc == SQLITE_OK, let db = handle else { throw CocoaError(.fileWriteUnknown) }
        sqlite3_busy_timeout(db,1000)
        guard sqlite3_exec(db,"CREATE TABLE IF NOT EXISTS state(id INTEGER PRIMARY KEY, body BLOB NOT NULL)",nil,nil,nil) == SQLITE_OK
        else { throw CocoaError(.fileWriteUnknown) }
        return try body(db)
    }
    static func read(at url: URL = file) throws -> Board? {
        try perform(url) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db,"SELECT body FROM state WHERE id=1",-1,&statement,nil) == SQLITE_OK
            else { throw CocoaError(.fileReadUnknown) }
            let rc = sqlite3_step(statement)
            if rc == SQLITE_DONE { return nil }
            guard rc == SQLITE_ROW, let bytes = sqlite3_column_blob(statement,0) else { throw CocoaError(.fileReadCorruptFile) }
            let board = try JSONDecoder().decode(Board.self,from:Data(bytes:bytes,count:Int(sqlite3_column_bytes(statement,0))))
            guard board.valid else { throw CocoaError(.fileReadCorruptFile) }
            return board
        }
    }
    static func write(_ board: Board, at url: URL = file) throws {
        guard board.valid else { throw CocoaError(.fileWriteInvalidFileName) }
        let data = try JSONEncoder().encode(board)
        try perform(url) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db,"INSERT OR REPLACE INTO state VALUES (1,?)",-1,&statement,nil) == SQLITE_OK
            else { throw CocoaError(.fileWriteUnknown) }
            try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                defer { sqlite3_clear_bindings(statement) }
                guard sqlite3_bind_blob(statement,1,raw.baseAddress,Int32(raw.count),nil) == SQLITE_OK,
                      sqlite3_step(statement) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
            }
        }
    }
}

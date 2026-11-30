import Foundation

public struct AppCount: Hashable, Sendable, Identifiable {
    public var app: String
    public var bundleID: String?
    public var count: Int
    public var id: String { app }
}

public actor ShotStore {
    private let db: SQLiteDB
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    private static let columns =
        "s.id, s.path, s.created, s.app, s.bundle, s.title, s.host, s.width, s.height, s.text, s.opened, s.hash, s.source, s.sensitive"

    public init(url: URL) throws {
        let db = try SQLiteDB(path: url.path)
        try Self.migrate(db)
        self.db = db
    }

    private static func migrate(_ db: SQLiteDB) throws {
        try db.exec("PRAGMA journal_mode = WAL")
        try db.exec("PRAGMA synchronous = NORMAL")
        try db.exec("PRAGMA temp_store = MEMORY")
        try db.exec(
            """
            CREATE TABLE IF NOT EXISTS shots (
                id INTEGER PRIMARY KEY,
                path TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                created REAL NOT NULL,
                app TEXT,
                bundle TEXT,
                title TEXT,
                host TEXT,
                width INTEGER NOT NULL DEFAULT 0,
                height INTEGER NOT NULL DEFAULT 0,
                text TEXT NOT NULL DEFAULT '',
                boxes BLOB,
                opened INTEGER NOT NULL DEFAULT 0,
                hash INTEGER NOT NULL DEFAULT 0,
                source INTEGER NOT NULL DEFAULT 0,
                sensitive INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS shots_created ON shots(created DESC);
            CREATE INDEX IF NOT EXISTS shots_app ON shots(app);
            CREATE VIRTUAL TABLE IF NOT EXISTS shots_fts USING fts5(
                name, text, app, host, title,
                content = 'shots', content_rowid = 'id',
                tokenize = 'trigram remove_diacritics 1'
            );
            CREATE TRIGGER IF NOT EXISTS shots_ai AFTER INSERT ON shots BEGIN
                INSERT INTO shots_fts(rowid, name, text, app, host, title)
                VALUES (new.id, new.name, new.text, new.app, new.host, new.title);
            END;
            CREATE TRIGGER IF NOT EXISTS shots_ad AFTER DELETE ON shots BEGIN
                INSERT INTO shots_fts(shots_fts, rowid, name, text, app, host, title)
                VALUES ('delete', old.id, old.name, old.text, old.app, old.host, old.title);
            END;
            CREATE TRIGGER IF NOT EXISTS shots_au AFTER UPDATE OF name, text, app, host, title ON shots BEGIN
                INSERT INTO shots_fts(shots_fts, rowid, name, text, app, host, title)
                VALUES ('delete', old.id, old.name, old.text, old.app, old.host, old.title);
                INSERT INTO shots_fts(rowid, name, text, app, host, title)
                VALUES (new.id, new.name, new.text, new.app, new.host, new.title);
            END;
            """
        )
    }

    private func shot(from row: SQLRow) -> Shot {
        Shot(
            id: row.int(0),
            path: row.text(1) ?? "",
            created: Date(timeIntervalSince1970: row.double(2)),
            app: row.text(3),
            bundleID: row.text(4),
            windowTitle: row.text(5),
            host: row.text(6),
            width: Int(row.int(7)),
            height: Int(row.int(8)),
            text: row.text(9) ?? "",
            opened: row.int(10) != 0,
            hash: UInt64(bitPattern: row.int(11)),
            source: ShotSource(rawValue: Int(row.int(12))) ?? .capture,
            sensitiveCount: Int(row.int(13))
        )
    }

    private static func displayName(_ path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    @discardableResult
    public func insert(_ draft: ShotDraft) throws -> Shot {
        let boxes = try encoder.encode(draft.boxes)
        try db.run(
            """
            INSERT INTO shots (path, name, created, app, bundle, title, host, width, height, text, boxes, hash, source, sensitive)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(path) DO UPDATE SET
                text = excluded.text, boxes = excluded.boxes, hash = excluded.hash,
                width = excluded.width, height = excluded.height, sensitive = excluded.sensitive
            """,
            [
                .text(draft.path), .text(Self.displayName(draft.path)), .double(draft.created.timeIntervalSince1970),
                .optionalText(draft.app), .optionalText(draft.bundleID), .optionalText(draft.windowTitle),
                .optionalText(draft.host), .int(Int64(draft.width)), .int(Int64(draft.height)),
                .text(draft.text), .blob(boxes), .int(Int64(bitPattern: draft.hash)), .int(Int64(draft.source.rawValue)),
                .int(Int64(draft.boxes.sensitive.count)),
            ]
        )
        guard let shot = try shot(path: draft.path) else { throw SQLiteError.step("insert lost \(draft.path)") }
        return shot
    }

    public func shot(path: String) throws -> Shot? {
        try db.query("SELECT \(Self.columns) FROM shots s WHERE s.path = ?", [.text(path)], shot(from:)).first
    }

    public func shot(id: Int64) throws -> Shot? {
        try db.query("SELECT \(Self.columns) FROM shots s WHERE s.id = ?", [.int(id)], shot(from:)).first
    }

    public func contains(path: String) throws -> Bool {
        try !db.query("SELECT 1 FROM shots WHERE path = ?", [.text(path)]) { _ in true }.isEmpty
    }

    public func recent(limit: Int) throws -> [Shot] {
        try db.query("SELECT \(Self.columns) FROM shots s ORDER BY s.created DESC LIMIT ?", [.int(Int64(limit))], shot(from:))
    }

    public func all() throws -> [Shot] {
        try db.query("SELECT \(Self.columns) FROM shots s ORDER BY s.created DESC", [], shot(from:))
    }

    public func count() throws -> Int {
        try db.query("SELECT count(*) FROM shots") { Int($0.int(0)) }.first ?? 0
    }

    public func boxes(id: Int64) throws -> ShotBoxes {
        guard let data = try db.query("SELECT boxes FROM shots WHERE id = ?", [.int(id)], { $0.blob(0) }).first ?? nil
        else { return .empty }
        return (try? decoder.decode(ShotBoxes.self, from: data)) ?? .empty
    }

    public func apps() throws -> [AppCount] {
        try db.query(
            "SELECT app, max(bundle), count(*) FROM shots WHERE app IS NOT NULL AND app != '' GROUP BY app ORDER BY count(*) DESC, app"
        ) { AppCount(app: $0.text(0) ?? "", bundleID: $0.text(1), count: Int($0.int(2))) }
    }

    public func move(id: Int64, to path: String) throws {
        try db.run("UPDATE shots SET path = ?, name = ? WHERE id = ?", [.text(path), .text(Self.displayName(path)), .int(id)])
    }

    public func markOpened(id: Int64) throws {
        try db.run("UPDATE shots SET opened = 1 WHERE id = ? AND opened = 0", [.int(id)])
    }

    public func replaceContent(id: Int64, text: String, boxes: ShotBoxes, hash: UInt64, width: Int, height: Int) throws {
        try db.run(
            "UPDATE shots SET text = ?, boxes = ?, hash = ?, width = ?, height = ?, sensitive = ? WHERE id = ?",
            [
                .text(text), .blob(try encoder.encode(boxes)), .int(Int64(bitPattern: hash)),
                .int(Int64(width)), .int(Int64(height)), .int(Int64(boxes.sensitive.count)), .int(id),
            ]
        )
    }

    public func delete(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        try db.transaction {
            for id in ids { try db.run("DELETE FROM shots WHERE id = ?", [.int(id)]) }
        }
    }

    public func paths() throws -> [(id: Int64, path: String)] {
        try db.query("SELECT id, path FROM shots") { (id: $0.int(0), path: $0.text(1) ?? "") }
    }

    public func search(_ query: SearchQuery, limit: Int = 800) throws -> [Shot] {
        var clauses: [String] = []
        var arguments: [SQLValue] = []

        if let range = query.dateRange {
            clauses.append("s.created >= ? AND s.created < ?")
            arguments += [.double(range.lowerBound.timeIntervalSince1970), .double(range.upperBound.timeIntervalSince1970)]
        }
        if let app = query.app {
            clauses.append("lower(s.app) LIKE ?")
            arguments.append(.text(app.lowercased() + "%"))
        }
        if let source = query.source {
            clauses.append("s.source = ?")
            arguments.append(.int(Int64(source.rawValue)))
        }

        let folded = query.terms.map(Fuzzy.fold)
        let longTerms = folded.filter { $0.count >= 3 }
        for term in folded where term.count < 3 {
            clauses.append(
                "(instr(lower(s.name), ?) > 0 OR instr(lower(s.text), ?) > 0 OR instr(lower(coalesce(s.app, '')), ?) > 0)"
            )
            arguments += [.text(term), .text(term), .text(term)]
        }

        let filter = clauses.isEmpty ? "" : " AND " + clauses.joined(separator: " AND ")

        guard !longTerms.isEmpty else {
            let sql = "SELECT \(Self.columns) FROM shots s WHERE 1 = 1\(filter) ORDER BY s.created DESC LIMIT ?"
            return try db.query(sql, arguments + [.int(Int64(limit))], shot(from:))
        }

        let ranked = """
            SELECT \(Self.columns) FROM shots_fts f JOIN shots s ON s.id = f.rowid
            WHERE shots_fts MATCH ?\(filter)
            ORDER BY bm25(shots_fts, 10.0, 1.0, 5.0, 5.0, 3.0), s.created DESC LIMIT ?
            """

        let exact = longTerms.map(Self.quote).joined(separator: " AND ")
        let results = try db.query(ranked, [.text(exact)] + arguments + [.int(Int64(limit))], shot(from:))
        if !results.isEmpty || longTerms.allSatisfy({ $0.count < 4 }) { return results }

        let grams = Set(longTerms.flatMap(Fuzzy.trigrams)).map(Self.quote).joined(separator: " OR ")
        guard !grams.isEmpty else { return [] }
        let candidates = try db.query(ranked, [.text(grams)] + arguments + [.int(300)], shot(from:))
        return candidates.filter { shot in
            let haystack = [shot.name, shot.text, shot.app ?? "", shot.host ?? "", shot.windowTitle ?? ""].joined(separator: " ")
            return longTerms.allSatisfy { Fuzzy.matches(term: $0, in: haystack) }
        }
    }

    private static func quote(_ term: String) -> String {
        "\"" + term.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

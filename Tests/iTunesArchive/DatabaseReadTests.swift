//
//  DatabaseReadTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct DatabaseReadTests {
  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "DatabaseReadTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func memory() throws -> Database {
    try Database(context: Database.Context(storage: .memory, loggingToken: nil))
  }

  /// A file database with a few rows, closed so it can be opened again.
  private func makeFile(named name: String = "read.db", in directory: URL) async throws -> URL {
    let url = directory.appending(path: name)
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await db.execute(
      "CREATE TABLE t (id INTEGER PRIMARY KEY, name TEXT, year INTEGER, note TEXT);")
    try await db.execute(
      "INSERT INTO t (name, year, note) VALUES ('one', 2001, NULL), ('two', 2002, 'x'), ('three', 2003, NULL);"
    )
    await db.close()
    return url
  }

  // MARK: Read only

  @Test func readOnlyConnectionReadsAndCannotWrite() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeFile(in: directory)

    let db = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let rows = try await db.query("SELECT COUNT(*) AS n FROM t")
    #expect(try rows[0].int("n") == 3)

    await #expect(throws: DatabaseError.self) {
      try await db.execute("INSERT INTO t (name, year) VALUES ('four', 2004)")
    }
    let after = try await db.query("SELECT COUNT(*) AS n FROM t")
    #expect(try after[0].int("n") == 3)
    await db.close()
  }

  @Test func readOnlyOpenOfAMissingFileFailsAndCreatesNothing() throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "missing.db")

    #expect(throws: DatabaseError.self) {
      _ = try Database(
        context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    }
    #expect(!FileManager.default.fileExists(atPath: url.path))
  }

  @Test func readOnlyConnectionLeavesTheFileUnchanged() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeFile(in: directory)
    let before = try Data(contentsOf: url)

    let db = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    _ = try await db.query("SELECT * FROM t")
    await db.close()

    #expect(try Data(contentsOf: url) == before)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["read.db"])
  }

  @Test func aPathWithQuestionMarkHashAndSpaceOpens() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeFile(named: "a ?b#c.db", in: directory)

    let db = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let rows = try await db.query("SELECT COUNT(*) AS n FROM t")
    #expect(try rows[0].int("n") == 3)
    await db.close()
  }

  // MARK: Busy timeout

  @Test func busyTimeoutIsSetOnTheConnection() async throws {
    let db = try memory()
    let rows = try await db.query("PRAGMA busy_timeout")
    #expect(try rows[0].int("timeout") == 5000)
    await db.close()

    let short = try Database(
      context: Database.Context(storage: .memory, loggingToken: nil, busyTimeout: 25))
    let shortRows = try await short.query("PRAGMA busy_timeout")
    #expect(try shortRows[0].int("timeout") == 25)
    await short.close()
  }

  // MARK: Named arguments

  @Test func namedArgumentsAreBoundByName() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeFile(in: directory)
    let db = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))

    // The arguments are not in the order of the parameters, and :year is used twice.
    let rows = try await db.query(
      "SELECT name FROM t WHERE year >= :year AND year <= :year + 1 AND name != :skip ORDER BY id",
      arguments: ["skip": .string("one"), "year": .integer(2001)])
    #expect(try rows.map { try $0.string("name") } == ["two"])
    await db.close()
  }

  @Test func aMissingNamedArgumentThrowsAndDoesNotRunWithNull() async throws {
    let db = try memory()
    try await db.execute("CREATE TABLE t (year INTEGER); INSERT INTO t VALUES (1), (2);")

    // With :year NULL, `:year IS NULL OR year = :year` would return every row.
    await #expect(throws: DatabaseError.self) {
      _ = try await db.query("SELECT year FROM t WHERE :year IS NULL OR year = :year")
    }
    await db.close()
  }

  @Test func anExtraNamedArgumentThrows() async throws {
    let db = try memory()
    await #expect(throws: DatabaseError.self) {
      _ = try await db.query("SELECT 1 AS one", arguments: ["year": .integer(2024)])
    }
    await db.close()
  }

  @Test func aPositionalParameterIsNotANamedOne() async throws {
    let db = try memory()
    await #expect(throws: DatabaseError.self) {
      _ = try await db.query("SELECT ? AS one", arguments: ["one": .integer(1)])
    }
    await db.close()
  }

  @Test func nullIsBoundExplicitly() async throws {
    let db = try memory()
    let rows = try await db.query(
      "SELECT :value IS NULL AS valueisnull, typeof(:value) AS kind", arguments: ["value": .null])
    #expect(try rows[0].int("valueisnull") == 1)
    #expect(try rows[0].string("kind") == "null")
    await db.close()
  }

  @Test func aTextYearMatchesAndAnIntegerYearDoesNotMatchSubstr() async throws {
    let db = try memory()
    try await db.execute(
      "CREATE TABLE p (date TEXT); INSERT INTO p VALUES ('2024-05-01T10:00:00Z');")

    let asText = try await db.query(
      "SELECT COUNT(*) AS n FROM p WHERE substr(date, 1, 4) = :year",
      arguments: ["year": .string("2024")])
    let asInteger = try await db.query(
      "SELECT COUNT(*) AS n FROM p WHERE substr(date, 1, 4) = :year",
      arguments: ["year": .integer(2024)])
    #expect(try asText[0].int("n") == 1)
    #expect(try asInteger[0].int("n") == 0)

    // A half-open range compares text with text, and does not depend on the type of the year.
    let range = try await db.query(
      "SELECT COUNT(*) AS n FROM p WHERE date >= :lo AND date < :hi",
      arguments: ["lo": .string("2024-01-01T00:00:00Z"), "hi": .string("2025-01-01T00:00:00Z")])
    #expect(try range[0].int("n") == 1)
    await db.close()
  }

  @Test func moreThanOneStatementThrows() async throws {
    let db = try memory()
    await #expect(throws: DatabaseError.self) {
      _ = try await db.query("SELECT 1; SELECT 2")
    }
    // A trailing semicolon and whitespace are not a second statement.
    let rows = try await db.query("SELECT 1 AS one;\n")
    #expect(try rows[0].int("one") == 1)
    await db.close()
  }

  // MARK: Positional arguments

  @Test func positionalArgumentsMustMatchTheParameters() async throws {
    let db = try memory()
    try await db.execute("CREATE TABLE t (a INTEGER, b INTEGER); INSERT INTO t VALUES (1, 2);")

    let ok = try await db.execute(
      query: "SELECT a FROM t WHERE a = ? AND b = ?", arguments: [.integer(1), .integer(2)])
    #expect(ok[0].count == 1)

    await #expect(throws: DatabaseError.self) {
      _ = try await db.execute(query: "SELECT a FROM t WHERE a = ?", arguments: [])
    }
    await #expect(throws: DatabaseError.self) {
      _ = try await db.execute(query: "SELECT a FROM t", arguments: [.integer(1)])
    }
    await db.close()
  }

  // MARK: Typed access to a row

  @Test func rowAccessorsReadTypedValues() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeFile(in: directory)
    let db = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))

    let rows = try await db.query("SELECT name, year, note FROM t ORDER BY id")
    #expect(try rows[0].string("name") == "one")
    #expect(try rows[0].int("year") == 2001)
    #expect(try rows[0].optionalString("note") == nil)
    #expect(try rows[0].optionalInt("note") == nil)
    #expect(try rows[1].optionalString("note") == "x")
    #expect(rows[1][column: "name"]?.string == "two")
    #expect(rows[1][column: "empty"] == nil)
    await db.close()
  }

  @Test func rowAccessorsThrowForAMissingColumnOrTheWrongType() async throws {
    let db = try memory()
    let rows = try await db.query("SELECT 'text' AS name, 7 AS number, NULL AS empty")

    #expect(throws: DatabaseError.self) { try rows[0].int("absent") }
    #expect(throws: DatabaseError.self) { try rows[0].string("number") }
    #expect(throws: DatabaseError.self) { try rows[0].int("name") }
    #expect(throws: DatabaseError.self) { try rows[0].int("empty") }
    #expect(throws: DatabaseError.self) { try rows[0].string("empty") }
    #expect(throws: DatabaseError.self) { try rows[0].optionalInt("name") }
    #expect(throws: DatabaseError.self) { try rows[0].optionalString("number") }
    #expect(throws: DatabaseError.self) { try rows[0].optionalString("absent") }
    await db.close()
  }

  // MARK: Integrity

  @Test func anIntactDatabasePassesTheIntegrityCheck() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.checkIntegrity()
    await db.close()
  }
}

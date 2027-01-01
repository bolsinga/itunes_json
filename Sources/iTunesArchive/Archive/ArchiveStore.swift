//
//  ArchiveStore.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// Reads an archive file through one read-only connection, so a mistake in a query cannot change
/// the archive. When a create replaces the file, the next question opens the new one.
package actor ArchiveStore: ArchiveReading {
  /// Which file is at a path. A create renames a new file over the old one, so the identity changes.
  private struct FileIdentity: Equatable {
    let device: UInt64
    let inode: UInt64

    init(of file: URL) throws {
      var info = stat()
      guard stat(file.path, &info) == 0 else {
        throw ArchiveRunError.noArchive(path: file.path)
      }
      device = UInt64(info.st_dev)
      inode = UInt64(info.st_ino)
    }
  }

  private let file: URL
  private let timeZone: TimeZone
  private var connection: (database: Database, identity: FileIdentity)?
  /// The file whose schema version was found to be the one this version reads.
  private var checkedIdentity: FileIdentity?

  /// Throws when there is no archive at `file`.
  package init(file: URL) throws {
    try self.init(file: file, timeZone: .current)
  }

  package init(file: URL, timeZone: TimeZone) throws {
    self.file = file
    self.timeZone = timeZone
    connection = try Self.open(file)
  }

  private static func open(_ file: URL) throws -> (database: Database, identity: FileIdentity) {
    let identity = try FileIdentity(of: file)
    let database = try Database(
      context: Database.Context(storage: .file(file), loggingToken: nil, readOnly: true))
    return (database, identity)
  }

  /// The connection to the file that is at the path now.
  private func current() throws -> Database {
    let identity = try FileIdentity(of: file)
    if let connection, connection.identity == identity { return connection.database }
    // Nothing is awaited between here and the assignment, so a second question cannot also replace it.
    let stale = connection
    let fresh = try Self.open(file)
    connection = fresh
    if let stale { Task { await stale.database.close() } }
    return fresh.database
  }

  private func run<Query: ArchiveQuery>(_ query: Query) async throws -> Query.Output {
    let database = try current()
    let rows: [Database.Row]
    do {
      try await checkSchema(of: database)
      rows = try await database.query(query.sql, arguments: query.arguments)
    } catch DatabaseError.hotJournal {
      // The connection stays read-only, so a question cannot change the archive. It works again
      // after an update rolled the journal back.
      throw ArchiveReadError.interruptedUpdate(path: file.path)
    }
    return try query.decode(rows)
  }

  /// Throws when the archive is of another schema version, once for each file that is opened.
  private func checkSchema(of database: Database) async throws {
    guard let identity = connection?.identity, identity != checkedIdentity else { return }
    let rows = try await database.query(
      "SELECT value FROM archivestate WHERE key = 'schemaversion'")
    let found = try rows.first?.optionalString("value")
    guard found == ArchiveSchema.version else {
      throw ArchiveReadError.schemaVersion(found: found, expected: ArchiveSchema.version)
    }
    checkedIdentity = identity
  }

  /// How many times a file that changes while it is counted is counted again.
  private static let countAttempts = 3

  /// The counts, with the version of the file that they are of. A file that changes while it is
  /// counted is counted again, so that the version is the one that was counted.
  package func counts() async throws -> ArchiveCounts {
    var version = try ArchiveVersion(of: file)
    var attempt = 1
    while true {
      var counts = try await run(Counts())
      let after = try ArchiveVersion(of: file)
      if after == version || attempt == Self.countAttempts {
        counts.version = after
        return counts
      }
      version = after
      attempt += 1
    }
  }

  package func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem] {
    try await run(
      TopPlays(
        subject: subject, measure: measure, period: period, released: released, limit: limit,
        timeZone: timeZone))
  }

  package func playYears() async throws -> [Int] {
    try await run(PlayYears(timeZone: timeZone))
  }

  /// The plays and play time of a year, or of one month, 1 to 12, of it, in the store's time zone.
  package func plays(in year: Int, month: Int? = nil) async throws -> PeriodPlays {
    try await run(PlaysInPeriod(year: year, month: month, timeZone: timeZone))
  }

  /// The plays, play time and artists of all time, a year or a month, in the store's time zone.
  package func totals(in period: PlayPeriod) async throws -> PeriodTotals {
    try await run(TotalsInPeriod(period: period, timeZone: timeZone))
  }

  /// The years are the years of the plays and of the snapshots, read first, so a play added
  /// between the reads is left out until the next question.
  package func playsPerYear() async throws -> [YearPlays] {
    let snapshots = try await run(SnapshotsPerYear())
    let years = try await playYears() + snapshots.keys
    guard let first = years.min(), let last = years.max() else { return [] }
    let plays = try await run(PlaysPerYear(years: first...last, timeZone: timeZone))
    return plays.map { year in
      var year = year
      year.snapshots = snapshots[year.year] ?? 0
      return year
    }
  }

  /// The plays are read in one transaction. Reading the rows is on this actor, which is the one that
  /// has the connection, and making the columns from them is not, so a question can be answered
  /// meanwhile.
  package func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory {
    let query = ListeningHistoryQuery(policy: policy)
    return try await query.history(from: try await read(query.statements))
  }

  /// The songs are read in one transaction, and the history is made from them off this actor, as
  /// for the plays.
  package func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory {
    let query = AdditionsHistoryQuery(timeZone: timeZone)
    return try await query.history(from: try await read(query.statements))
  }

  /// The rows of some statements, read in one transaction.
  private func read(_ statements: [(sql: String, arguments: [String: Database.Value])])
    async throws -> [[Database.Row]]
  {
    do {
      let database = try current()
      try await checkSchema(of: database)
      return try await database.queries(statements)
    } catch DatabaseError.hotJournal {
      throw ArchiveReadError.interruptedUpdate(path: file.path)
    }
  }

  /// Closes the connection. A question after this opens it again.
  package func close() async {
    guard let connection else { return }
    self.connection = nil
    await connection.database.close()
  }
}

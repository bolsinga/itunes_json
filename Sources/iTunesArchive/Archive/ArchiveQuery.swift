//
//  ArchiveQuery.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// A question to the archive: its SQL, its arguments and how its rows become a value. The SQL of a
/// query is checked against the real schema by the tests.
package protocol ArchiveQuery: Sendable {
  associatedtype Output: Sendable
  var sql: String { get }
  var arguments: [String: Database.Value] { get }
  func decode(_ rows: [Database.Row]) throws -> Output
}

package enum ArchiveReadError: Error, CustomStringConvertible {
  case invalidYear(Int)

  package var description: String {
    switch self {
    case .invalidYear(let year): "\(year) is not a year."
    }
  }
}

/// The songs that count: not the old songs that a successor replaced. The fold already writes a
/// carried play under the successor, so counting the old song too would count it twice.
private let currentSongs = "itunesid NOT IN (SELECT itunesid FROM successors)"

package struct Counts: ArchiveQuery {
  package init() {}

  package var sql: String {
    """
    SELECT
      (SELECT COUNT(DISTINCT artistid) FROM songs WHERE \(currentSongs)) AS artists,
      (SELECT COUNT(*) FROM songs WHERE \(currentSongs)) AS songs,
      (SELECT COUNT(DISTINCT albumid) FROM songs WHERE \(currentSongs)) AS albums,
      (SELECT COALESCE(SUM(delta), 0) FROM plays WHERE \(currentSongs)) AS plays
    """
  }

  package var arguments: [String: Database.Value] { [:] }

  package func decode(_ rows: [Database.Row]) throws -> ArchiveCounts {
    guard let row = rows.first else { throw DatabaseError.missingColumn("artists") }
    return ArchiveCounts(
      artists: try row.int("artists"), songs: try row.int("songs"), albums: try row.int("albums"),
      plays: try row.int("plays"))
  }
}

package struct TopPlays: ArchiveQuery {
  package let subject: RankingSubject
  package let limit: Int
  /// The half-open range of `plays.date` of a year. `plays.date` is a UTC string that is always 20
  /// characters, so comparing text is safe. `substr(date, 1, 4)` is not used: it has no affinity,
  /// so a bound integer never matches. The zone is fixed here, so daylight saving does not matter.
  private let range: (lower: String, upper: String)?

  package init(
    subject: RankingSubject, period: PlayPeriod, limit: Int, timeZone: TimeZone = .current
  ) throws {
    self.subject = subject
    self.limit = max(limit, 0)
    switch period {
    case .allTime:
      range = nil
    case .year(let year):
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      guard let start = calendar.date(from: DateComponents(year: year)),
        let end = calendar.date(byAdding: .year, value: 1, to: start)
      else { throw ArchiveReadError.invalidYear(year) }
      let style = Date.ISO8601FormatStyle(timeZone: .gmt)
      range = (start.formatted(style), end.formatted(style))
    }
  }

  package var sql: String {
    let (columns, joins, group): (String, String, String) =
      switch subject {
      case .artist:
        (
          "a.id AS id, a.name AS title, NULL AS artist, NULL AS album",
          "JOIN artists a ON a.id = s.artistid", "a.id"
        )
      case .album:
        (
          """
          al.id AS id, al.name AS title,
            CASE WHEN al.compilation = 1 THEN NULL ELSE ar.name END AS artist, NULL AS album
          """,
          "JOIN albums al ON al.id = s.albumid JOIN artists ar ON ar.id = al.artistid", "al.id"
        )
      case .song:
        (
          "s.rowid AS id, s.name AS title, ar.name AS artist, al.name AS album",
          "JOIN artists ar ON ar.id = s.artistid JOIN albums al ON al.id = s.albumid",
          "s.itunesid"
        )
      }
    return """
      SELECT \(columns), SUM(p.delta) AS plays
      FROM plays p
      JOIN songs s ON s.itunesid = p.itunesid
      \(joins)
      WHERE p.\(currentSongs)\(range == nil ? "" : " AND p.date >= :lower AND p.date < :upper")
      GROUP BY \(group)
      ORDER BY plays DESC, title, id
      LIMIT :limit
      """
  }

  package var arguments: [String: Database.Value] {
    var arguments: [String: Database.Value] = ["limit": .integer(Int64(limit))]
    if let range {
      arguments["lower"] = .string(range.lower)
      arguments["upper"] = .string(range.upper)
    }
    return arguments
  }

  /// Every ranking breaks ties by name, then id, so the order is the same every time. The rank is
  /// the position.
  package func decode(_ rows: [Database.Row]) throws -> [RankedItem] {
    try rows.enumerated().map { index, row in
      RankedItem(
        id: try row.int("id"), rank: index + 1, title: try row.string("title"),
        artist: try row.optionalString("artist"), album: try row.optionalString("album"),
        plays: try row.int("plays"))
    }
  }
}

package struct PlayYears: ArchiveQuery {
  private let timeZone: TimeZone

  package init(timeZone: TimeZone = .current) {
    self.timeZone = timeZone
  }

  package var sql: String { "SELECT MIN(date) AS first, MAX(date) AS last FROM plays" }

  package var arguments: [String: Database.Value] { [:] }

  package func decode(_ rows: [Database.Row]) throws -> [Int] {
    guard let row = rows.first,
      let first = try row.optionalString("first")?.iso8601Date,
      let last = try row.optionalString("last")?.iso8601Date
    else { return [] }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return Array(calendar.component(.year, from: first)...calendar.component(.year, from: last))
  }
}

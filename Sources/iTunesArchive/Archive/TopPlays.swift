//
//  TopPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package struct TopPlays: ArchiveQuery {
  package let subject: RankingSubject
  package let measure: RankingMeasure
  package let limit: Int
  /// The half-open range of `plays.date` of a year. `plays.date` is a UTC string that is always 20
  /// characters, so comparing text is safe. The zone is fixed here, so daylight saving does not
  /// matter.
  private let range: (lower: String, upper: String)?

  package init(
    subject: RankingSubject, measure: RankingMeasure = .plays, period: PlayPeriod, limit: Int,
    timeZone: TimeZone = .current
  ) throws {
    self.subject = subject
    self.measure = measure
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
    // Both sums are always selected, and the measure only chooses the order. A song has one
    // duration, in milliseconds, so a play counts the song's current duration.
    let order =
      switch measure {
      case .plays: "plays DESC, playtime DESC"
      case .playTime: "playtime DESC, plays DESC"
      }
    return """
      SELECT \(columns), SUM(p.delta) AS plays, SUM(p.delta * s.duration) AS playtime
      FROM plays p
      JOIN songs s ON s.itunesid = p.itunesid
      \(joins)
      WHERE p.\(currentSongs)\(range == nil ? "" : " AND p.date >= :lower AND p.date < :upper")
      GROUP BY \(group)
      ORDER BY \(order), title, id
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
        plays: try row.int("plays"), playTime: try row.int("playtime"))
    }
  }
}

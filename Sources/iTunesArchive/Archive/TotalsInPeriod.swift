//
//  TotalsInPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// The plays, play time and artists of all time, a year or a month, in a time zone. A play counts
/// in the period of its date, as for `PlaysInPeriod`, and an artist is the artist of the song, as
/// for a ranking of artists.
struct TotalsInPeriod: ArchiveQuery {
  let period: PlayPeriod
  /// The range of `plays.date` of the period, or nil for all time.
  private let range: (lower: String, upper: String)?

  init(period: PlayPeriod, timeZone: TimeZone = .current) throws {
    self.period = period
    range = try Self.range(of: period, in: timeZone)
  }

  var sql: String {
    """
    SELECT COALESCE(SUM(p.delta), 0) AS plays, COALESCE(SUM(p.delta * s.duration), 0) AS playtime,
      COUNT(DISTINCT s.artistid) AS artists
    FROM plays p
    JOIN songs s ON s.itunesid = p.itunesid
    WHERE p.\(currentSongs)\(range == nil ? "" : " AND p.date >= :lower AND p.date < :upper")
    """
  }

  var arguments: [String: Database.Value] {
    guard let range else { return [:] }
    return ["lower": .string(range.lower), "upper": .string(range.upper)]
  }

  func decode(_ rows: [Database.Row]) throws -> PeriodTotals {
    guard let row = rows.first else {
      return PeriodTotals(period: period, plays: 0, playTime: 0, artists: 0)
    }
    return PeriodTotals(
      period: period, plays: try row.int("plays"), playTime: try row.int("playtime"),
      artists: try row.int("artists"))
  }
}

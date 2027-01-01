//
//  PlaysInPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// How often and for how long songs were played in a year, or in one month of it, in a time zone.
/// A play counts in the period of its date, as for `PlaysPerYear`, so the plays that a snapshot
/// found with only the last of them dated are all in the period of that date.
struct PlaysInPeriod: ArchiveQuery {
  let year: Int
  let month: Int?
  /// The range of `plays.date` of the period.
  private let range: (lower: String, upper: String)

  init(year: Int, month: Int? = nil, timeZone: TimeZone = .current) throws {
    self.year = year
    self.month = month
    range =
      if let month {
        try Self.range(ofMonth: month, in: year, timeZone: timeZone)
      } else {
        try Self.range(of: year, in: timeZone)
      }
  }

  /// A play's time is the current duration of its song, as for a ranking.
  var sql: String {
    """
    SELECT COALESCE(SUM(p.delta), 0) AS plays, COALESCE(SUM(p.delta * s.duration), 0) AS playtime
    FROM plays p
    JOIN songs s ON s.itunesid = p.itunesid
    WHERE p.\(currentSongs) AND p.date >= :lower AND p.date < :upper
    """
  }

  var arguments: [String: Database.Value] {
    ["lower": .string(range.lower), "upper": .string(range.upper)]
  }

  func decode(_ rows: [Database.Row]) throws -> PeriodPlays {
    guard let row = rows.first else {
      return PeriodPlays(year: year, month: month, plays: 0, playTime: 0)
    }
    return PeriodPlays(
      year: year, month: month, plays: try row.int("plays"), playTime: try row.int("playtime"))
  }
}

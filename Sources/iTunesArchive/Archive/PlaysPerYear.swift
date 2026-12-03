//
//  PlaysPerYear.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation

/// How often and for how long songs were played in each year of a range, in a time zone.
package struct PlaysPerYear: ArchiveQuery {
  package let years: ClosedRange<Int>
  /// The range of `plays.date` of each year, oldest first.
  private let ranges: [(lower: String, upper: String)]

  package init(years: ClosedRange<Int>, timeZone: TimeZone = .current) throws {
    self.years = years
    ranges = try years.map { try Self.range(of: $0, in: timeZone) }
  }

  /// The years are a small table of ranges, which every play is matched to. `CROSS JOIN` makes
  /// `plays` the outer loop, so it is read once, and a year with no plays has no row (`decode`
  /// adds it). A play's time is the current duration of its song, as for a ranking.
  package var sql: String {
    let values = (0..<years.count).map { "(:y\($0), :l\($0), :u\($0))" }.joined(separator: ", ")
    return """
      WITH years(year, lower, upper) AS (VALUES \(values))
      SELECT y.year AS year, SUM(p.delta) AS plays, SUM(p.delta * s.duration) AS playtime
      FROM plays p
      CROSS JOIN years y ON p.date >= y.lower AND p.date < y.upper
      JOIN songs s ON s.itunesid = p.itunesid
      WHERE p.\(currentSongs)
      GROUP BY y.year
      ORDER BY y.year
      """
  }

  package var arguments: [String: Database.Value] {
    var arguments: [String: Database.Value] = [:]
    for (index, year) in years.enumerated() {
      arguments["y\(index)"] = .integer(Int64(year))
      arguments["l\(index)"] = .string(ranges[index].lower)
      arguments["u\(index)"] = .string(ranges[index].upper)
    }
    return arguments
  }

  /// Every year of the range, the oldest first, and 0 for a year with no plays.
  package func decode(_ rows: [Database.Row]) throws -> [YearPlays] {
    var found: [Int: YearPlays] = [:]
    for row in rows {
      let year = try row.int("year")
      found[year] = YearPlays(
        year: year, plays: try row.int("plays"), playTime: try row.int("playtime"))
    }
    return years.map { found[$0] ?? YearPlays(year: $0, plays: 0, playTime: 0) }
  }
}

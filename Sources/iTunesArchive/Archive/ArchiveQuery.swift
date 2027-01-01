//
//  ArchiveQuery.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// A question to the archive: its SQL, its arguments and how its rows become a value. The SQL of a
/// query is checked against the real schema by the tests.
protocol ArchiveQuery: Sendable {
  associatedtype Output: Sendable
  var sql: String { get }
  var arguments: [String: Database.Value] { get }
  func decode(_ rows: [Database.Row]) throws -> Output
}

extension ArchiveQuery {
  /// The half-open range of `plays.date` of a year in a time zone. `plays.date` is a UTC string that
  /// is always 20 characters, so comparing text is safe. The zone is fixed here, so daylight saving
  /// does not matter.
  package static func range(of year: Int, in timeZone: TimeZone) throws -> (
    lower: String, upper: String
  ) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    guard let start = calendar.date(from: DateComponents(year: year)),
      let end = calendar.date(byAdding: .year, value: 1, to: start)
    else { throw ArchiveReadError.invalidYear(year) }
    let style = Date.ISO8601FormatStyle(timeZone: .gmt)
    return (start.formatted(style), end.formatted(style))
  }

  /// The half-open range of `plays.date` of a month, 1 to 12, of a year in a time zone, as for a
  /// year.
  package static func range(ofMonth month: Int, in year: Int, timeZone: TimeZone) throws -> (
    lower: String, upper: String
  ) {
    guard (1...12).contains(month) else { throw ArchiveReadError.invalidMonth(month) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    guard let start = calendar.date(from: DateComponents(year: year, month: month)),
      let end = calendar.date(byAdding: .month, value: 1, to: start)
    else { throw ArchiveReadError.invalidYear(year) }
    let style = Date.ISO8601FormatStyle(timeZone: .gmt)
    return (start.formatted(style), end.formatted(style))
  }

  /// The half-open range of `plays.date` of a period in a time zone, or nil for all time.
  static func range(of period: PlayPeriod, in timeZone: TimeZone) throws -> (
    lower: String, upper: String
  )? {
    switch period {
    case .allTime: nil
    case .year(let year): try range(of: year, in: timeZone)
    case .month(let year, let month): try range(ofMonth: month, in: year, timeZone: timeZone)
    }
  }

  /// The songs that count: not the old songs that a successor replaced. The fold already writes a
  /// carried play under the successor, so counting the old song too would count it twice. Songs
  /// that Music no longer has count, because the archive keeps what it has seen.
  var currentSongs: String { "itunesid NOT IN (SELECT itunesid FROM successors)" }
}

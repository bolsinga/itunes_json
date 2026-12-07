//
//  ListeningHistoryMonthsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryMonthsTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

  private func date(_ text: String) throws -> Date {
    try #require(text.iso8601Date)
  }

  /// A history of rows `(time, plays)`, in the order they are given, which is the order of time.
  private func history(_ rows: [(String, Int)], in zone: TimeZone = .gmt) throws -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone),
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: [nil])
    for (time, plays) in rows {
      builder.append(date: try date(time), song: 0, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private func counts(_ year: YearMonths) -> [Int] { year.months.map(\.plays) }

  @Test func aYearHasTwelveMonths() throws {
    let months = try history([("2026-01-15T10:00:00Z", 1), ("2026-03-02T10:00:00Z", 1)])
      .playsByMonth(in: 2026)
    #expect(months.months.map(\.month) == Array(1...12))
    #expect(counts(months) == [1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    #expect(months.undated == 0)
  }

  @Test func aYearWithNoPlaysHasTwelveZeros() throws {
    let months = try history([("2026-01-15T10:00:00Z", 1)]).playsByMonth(in: 2020)
    #expect(counts(months) == Array(repeating: 0, count: 12) && months.undated == 0)
    let empty = ListeningHistory(policy: .all(timeZone: .gmt)).playsByMonth(in: 2026)
    #expect(counts(empty) == Array(repeating: 0, count: 12))
  }

  @Test func theUndatedPlaysOfARowAreOfItsYear() throws {
    // 3 plays: one dated, two that are not. 5 on December 31 is of that year, not of the next.
    let history = try history([
      ("2025-12-31T23:00:00Z", 5), ("2026-02-01T10:00:00Z", 3), ("2026-02-02T10:00:00Z", 1),
    ])
    let year = history.playsByMonth(in: 2026)
    #expect(year.datedPlays == 2 && year.undated == 2 && year.totalPlays == 4)
    #expect(history.playsByMonth(in: 2025).undated == 4)
  }

  @Test func aMonthStartsAtMidnightInTheZone() throws {
    // March 1 00:00 in Los Angeles is 08:00 UTC.
    let history = try history(
      [("2026-03-01T07:59:59Z", 1), ("2026-03-01T08:00:00Z", 1)], in: Self.pacific)
    let months = history.playsByMonth(in: 2026)
    #expect(months.months[1].plays == 1 && months.months[2].plays == 1)
    #expect(months.months[2].start == (try date("2026-03-01T08:00:00Z")))
  }

  @Test func theZoneChoosesTheMonthAndTheYear() throws {
    // 23:30 UTC on December 31 is already January 1 in Tokyo, and still December 31 in Los Angeles.
    let rows = [("2025-12-31T23:30:00Z", 1)]
    let tokyo = try history(rows, in: Self.tokyo)
    #expect(tokyo.years == [2026])
    #expect(counts(tokyo.playsByMonth(in: 2026))[0] == 1)
    let utc = try history(rows)
    #expect(utc.years == [2025])
    #expect(counts(utc.playsByMonth(in: 2025))[11] == 1)
    let pacific = try history(rows, in: Self.pacific)
    #expect(counts(pacific.playsByMonth(in: 2025))[11] == 1)
    // A play at 23:30 on January 31 in Los Angeles is February 1 07:30 UTC.
    let boundary = try history([("2026-02-01T07:30:00Z", 1)], in: Self.pacific)
    #expect(counts(boundary.playsByMonth(in: 2026))[0] == 1)
  }

  @Test func daylightSavingDoesNotMoveAPlayToAnotherMonth() throws {
    // Los Angeles: the clocks change on March 8 and November 1 of 2026.
    let history = try history(
      [
        ("2026-03-08T09:59:00Z", 1), ("2026-03-08T10:00:00Z", 1), ("2026-11-01T08:30:00Z", 1),
        ("2026-11-01T09:30:00Z", 1),
      ], in: Self.pacific)
    let months = counts(history.playsByMonth(in: 2026))
    #expect(months[2] == 2 && months[10] == 2)
  }

  @Test func aLeapDayIsInFebruary() throws {
    let months = counts(
      try history([("2024-02-29T23:59:00Z", 1), ("2024-03-01T00:00:00Z", 1)])
        .playsByMonth(in: 2024))
    #expect(months[1] == 1 && months[2] == 1)
  }

  @Test func theNewYearBelongsToTheNewYear() throws {
    let history = try history([("2025-12-31T23:59:59Z", 1), ("2026-01-01T00:00:00Z", 1)])
    #expect(counts(history.playsByMonth(in: 2025))[11] == 1)
    #expect(counts(history.playsByMonth(in: 2025)).reduce(0, +) == 1)
    #expect(counts(history.playsByMonth(in: 2026))[0] == 1)
  }

  @Test func theYearsAreTheYearsThatHaveDatedPlays() throws {
    let history = try history([
      ("2015-06-01T10:00:00Z", 1), ("2015-07-01T10:00:00Z", 1), ("2018-01-01T00:00:00Z", 2),
      ("2020-12-31T23:59:59Z", 1),
    ])
    #expect(history.years == [2015, 2018, 2020])
    #expect(ListeningHistory(policy: .all(timeZone: .gmt)).years.isEmpty)
  }

  @Test func theMonthThatIsNotOverIsMarked() throws {
    let history = try history([("2026-03-02T10:00:00Z", 1)])
    #expect(history.playsByMonth(in: 2026, now: try date("2026-03-15T00:00:00Z")).partialMonth == 3)
    #expect(
      history.playsByMonth(in: 2026, now: try date("2027-01-01T00:00:00Z")).partialMonth == nil)
    #expect(
      history.playsByMonth(in: 2025, now: try date("2026-03-15T00:00:00Z")).partialMonth == nil)
  }

  @Test func rowsWithTheSameTimeAreAllCounted() throws {
    let months = try history([
      ("2026-05-01T10:00:00Z", 1), ("2026-05-01T10:00:00Z", 1), ("2026-05-01T10:00:00Z", 1),
    ]).playsByMonth(in: 2026)
    #expect(months.months[4].plays == 3)
  }

  @Test func theBusiestMonthIsOfAnyYear() throws {
    let history = try history([
      ("2024-02-01T10:00:00Z", 1), ("2024-02-02T10:00:00Z", 9), ("2025-07-01T10:00:00Z", 1),
      ("2025-07-02T10:00:00Z", 1), ("2025-07-03T10:00:00Z", 1),
    ])
    // February 2024 has 2 plays that have a time, July 2025 has 3. The plays that have no time are
    // in no month.
    #expect(history.busiestMonth == 3)
    #expect(ListeningHistory(policy: .all(timeZone: .gmt)).busiestMonth == 0)
  }
}

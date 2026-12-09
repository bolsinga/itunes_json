//
//  ListeningHistoryYearToDateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryYearToDateTests {
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
  private static let songs = [
    ListeningHistory.Song(id: "1", name: "a1", duration: 1000, artist: 0, album: 0)
  ]
  private static let albums = [ListeningHistory.Album(name: "First", owner: 0, compilation: false)]

  /// Rows `(time, plays)` in the order of time, and the days of the snapshots as ISO 8601 days.
  private func make(
    _ rows: [(String, Int)], snapshots: [String?] = ["2026-12-07T00:00:00Z"],
    in zone: TimeZone = .gmt
  ) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone), songs: Self.songs, albums: Self.albums, artists: ["Alpha"],
      snapshotDates: snapshots.map { $0.flatMap { $0.iso8601Date } })
    for (time, plays) in rows.sorted(by: { $0.0 < $1.0 }) {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private func plays(_ history: ListeningHistory, through: MonthDay) -> [Int] {
    history.yearsToDate(through: through).years.map(\.plays)
  }

  @Test func eachYearHasItsPlaysFromJanuaryFirstThroughTheDay() throws {
    let history = try make([
      ("2023-01-01T10:00:00Z", 1), ("2023-03-14T10:00:00Z", 1), ("2023-03-15T10:00:00Z", 1),
      ("2024-02-02T10:00:00Z", 1), ("2024-03-14T23:00:00Z", 1), ("2024-08-01T10:00:00Z", 1),
    ])
    let result = history.yearsToDate(through: MonthDay(month: 3, day: 14))
    #expect(result.years.map(\.year) == [2023, 2024])
    #expect(result.years.map(\.plays) == [2, 2])
    #expect(result.through == MonthDay(month: 3, day: 14))
  }

  @Test func theLeapDayIsInTheWindowsThatGoThroughIt() throws {
    // 2024 is a leap year. One play on February 28, one on February 29 and one on March 1.
    let history = try make([
      ("2024-02-28T10:00:00Z", 1), ("2024-02-29T10:00:00Z", 1), ("2024-03-01T10:00:00Z", 1),
      ("2023-02-28T10:00:00Z", 1), ("2023-03-01T10:00:00Z", 1),
    ])
    #expect(plays(history, through: MonthDay(month: 2, day: 28)) == [1, 1])
    // Through February 29, a year that has none is through February 28.
    #expect(plays(history, through: MonthDay(month: 2, day: 29)) == [1, 2])
    #expect(plays(history, through: MonthDay(month: 3, day: 1)) == [2, 3])
    #expect(plays(history, through: MonthDay(month: 12, day: 31)) == [2, 3])
  }

  @Test func aYearWithNoLeapDayIsObservedThroughFebruary29ByASnapshotOfMarch1() throws {
    let history = try make(
      [("2023-02-27T10:00:00Z", 1)], snapshots: ["2023-03-01T00:00:00Z"])
    let result = history.yearsToDate(through: MonthDay(month: 2, day: 29))
    #expect(result.years.map(\.observed) == [true])
    #expect(
      history.yearsToDate(through: MonthDay(month: 3, day: 1)).years.map(\.observed) == [false])
  }

  @Test func aDayThatIsNotADayIsTheNearestDay() {
    #expect(MonthDay(month: 2, day: 29) == MonthDay(month: 2, day: 29))
    #expect(MonthDay(month: 2, day: 30) == MonthDay(month: 2, day: 29))
    #expect(MonthDay(month: 13, day: 0) == MonthDay(month: 12, day: 1))
    #expect(MonthDay(month: 4, day: 31) == MonthDay(month: 4, day: 30))
    #expect(MonthDay.days(in: 2) == 29)
  }

  @Test func aHistoryWithNoLeapYearHasNoFebruary29() throws {
    // Every year from the first to the last is shown, so 2023 to 2025 has 2024.
    let history = try make([("2025-02-28T10:00:00Z", 1), ("2026-02-28T10:00:00Z", 1)])
    #expect(
      history.yearsToDate(through: MonthDay(month: 2, day: 29)).through
        == MonthDay(month: 2, day: 28))
    let leap = try make([("2023-02-28T10:00:00Z", 1), ("2024-02-28T10:00:00Z", 1)])
    #expect(
      leap.yearsToDate(through: MonthDay(month: 2, day: 29)).through == MonthDay(month: 2, day: 29))
    #expect(MonthDay.days(in: 2, hasLeapYear: false) == 28)
    #expect(MonthDay.days(in: 2, hasLeapYear: true) == 29)
    #expect(MonthDay.days(in: 3, hasLeapYear: false) == 31)
  }

  @Test func theLeapYearsAreTheOnesThatHaveFebruary29() {
    #expect(ListeningHistory.isLeap(2024) && ListeningHistory.isLeap(2000))
    #expect(!ListeningHistory.isLeap(2023) && !ListeningHistory.isLeap(1900))
  }

  @Test func aWindowIsObservedOnlyWhenASnapshotIsOfALaterDay() throws {
    let rows = [("2026-03-10T10:00:00Z", 1), ("2025-03-10T10:00:00Z", 1)]
    let history = try make(rows, snapshots: ["2026-03-11T00:00:00Z"])
    // The snapshot of March 11 is after March 10, and is not after March 11. An earlier year is
    // observed by it too.
    #expect(
      history.yearsToDate(through: MonthDay(month: 3, day: 10)).years.map(\.observed)
        == [true, true])
    #expect(
      history.yearsToDate(through: MonthDay(month: 3, day: 11)).years.map(\.observed)
        == [true, false])
    // A year is observed by a snapshot of a later year.
    let later = try make(rows, snapshots: ["2025-01-05T00:00:00Z", "2026-02-01T00:00:00Z"])
    #expect(
      later.yearsToDate(through: MonthDay(month: 3, day: 10)).years.map(\.observed)
        == [true, false])
    #expect(
      later.yearsToDate(through: MonthDay(month: 1, day: 10)).years.map(\.observed)
        == [true, true])
  }

  @Test func theNewestYearIsNotObservedPastTheLatestSnapshot() throws {
    let history = try make(
      [("2025-06-01T10:00:00Z", 1), ("2026-02-01T10:00:00Z", 1)],
      snapshots: ["2026-02-10T00:00:00Z"])
    let result = history.yearsToDate(through: MonthDay(month: 6, day: 1))
    #expect(result.years.map(\.observed) == [true, false])
    let earlier = history.yearsToDate(through: MonthDay(month: 2, day: 5))
    #expect(earlier.years.map(\.observed) == [true, true])
    #expect(earlier.lastSnapshot == "2026-02-10T00:00:00Z".iso8601Date)
  }

  @Test func snapshotsWithNoDateAreSkippedAndAllNilIsNothingObserved() throws {
    let rows = [("2026-01-02T10:00:00Z", 1)]
    let mixed = try make(rows, snapshots: [nil, "2026-02-01T00:00:00Z", nil])
    #expect(mixed.yearsToDate(through: MonthDay(month: 1, day: 5)).years.map(\.observed) == [true])
    let none = try make(rows, snapshots: [nil])
    #expect(none.yearsToDate(through: MonthDay(month: 1, day: 5)).years.map(\.observed) == [false])
    #expect(none.lastSnapshot == nil && none.latestCompleteDay == nil)
  }

  @Test func theDefaultDayIsTheDayBeforeTheLatestSnapshot() throws {
    let history = try make([("2026-12-01T10:00:00Z", 1)], snapshots: ["2026-12-07T00:00:00Z"])
    #expect(history.latestCompleteDay == MonthDay(month: 12, day: 6))
    let result = history.yearsToDate()
    #expect(result.through == MonthDay(month: 12, day: 6))
    #expect(result.years.map(\.observed) == [true])
    // In a zone before UTC the day of the snapshot has begun, and in one after it, it has not.
    let tokyo = try self.make(
      [("2026-12-01T10:00:00Z", 1)], snapshots: ["2026-12-07T00:00:00Z"], in: Self.tokyo)
    #expect(tokyo.latestCompleteDay == MonthDay(month: 12, day: 6))
    let west = try self.make(
      [("2026-12-01T10:00:00Z", 1)], snapshots: ["2026-12-07T00:00:00Z"],
      in: TimeZone(identifier: "America/Los_Angeles") ?? .gmt)
    #expect(west.latestCompleteDay == MonthDay(month: 12, day: 5))
    #expect(west.yearsToDate().years.map(\.observed) == [true])
  }

  @Test func withNoSnapshotDayTheDefaultIsToday() throws {
    let history = try make([("2026-01-02T10:00:00Z", 1)], snapshots: [nil])
    let now = try #require("2026-05-20T12:00:00Z".iso8601Date)
    #expect(history.yearsToDate(now: now).through == MonthDay(month: 5, day: 20))
  }

  @Test func aDayStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 16:00 UTC on March 14 is March 15 in Tokyo.
    let rows = [("2024-03-14T16:00:00Z", 1), ("2024-03-14T10:00:00Z", 1)]
    let utc = try make(rows)
    #expect(plays(utc, through: MonthDay(month: 3, day: 14)) == [2])
    let tokyo = try make(rows, in: Self.tokyo)
    #expect(plays(tokyo, through: MonthDay(month: 3, day: 14)) == [1])
    #expect(plays(tokyo, through: MonthDay(month: 3, day: 15)) == [2])
  }

  @Test func theShareOfPlaysWithNoTimeIsOfTheWindow() throws {
    // The window has 1 dated play and 3 more with no time. A play after it is not counted.
    let history = try make([("2025-02-05T10:00:00Z", 4), ("2025-09-05T10:00:00Z", 9)])
    let year = try #require(history.yearsToDate(through: MonthDay(month: 3, day: 1)).years.first)
    #expect(year.plays == 1 && abs(year.undatedShare - 0.75) < 1e-9)
  }

  @Test func aYearWithNoPlaysInTheWindowHasNone() throws {
    let history = try make([("2023-09-05T10:00:00Z", 1), ("2025-01-05T10:00:00Z", 1)])
    let result = history.yearsToDate(through: MonthDay(month: 3, day: 1))
    #expect(result.years.map(\.year) == [2023, 2024, 2025])
    #expect(result.years.map(\.plays) == [0, 0, 1])
  }

  @Test func noPlaysHaveNoYears() {
    let empty = ListeningHistory(policy: .all(timeZone: .gmt))
    #expect(empty.yearsToDate(through: MonthDay(month: 3, day: 1)).years.isEmpty)
  }
}

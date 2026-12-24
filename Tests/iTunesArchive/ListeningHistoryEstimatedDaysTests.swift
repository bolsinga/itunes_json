//
//  ListeningHistoryEstimatedDaysTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The estimate of the plays that have no time in the days (RFC 0008, Step 2).
struct ListeningHistoryEstimatedDaysTests {
  private func make(added: String? = nil, snapshots: [String], rows: [(String, Int, Int)])
    throws -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: [
        ListeningHistory.Song(
          id: "0", name: "s", duration: 1000, artist: 0, album: 0,
          added: added.flatMap { $0.iso8601Date })
      ],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots.map { $0.iso8601Date })
    for (time, plays, snapshot) in rows.sorted(by: { $0.0 < $1.0 }) {
      builder.append(
        date: try #require(time.iso8601Date), song: 0, plays: plays, snapshot: snapshot)
    }
    // The spread is even, so the shares are the time in each part. The weights of the half-life
    // have tests of their own.
    var history = builder.finish()
    history.undatedHalfLife = nil
    return history
  }

  private func day(_ calendar: YearCalendar, _ month: Int, _ day: Int) throws -> CalendarDay {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = .gmt
    let date = try #require(
      gregorian.date(from: DateComponents(year: calendar.year, month: month, day: day)))
    return try #require(calendar.days.first { $0.date == date })
  }

  @Test func theDaysOfASpanShareItsPlaysByTheTimeInEach() throws {
    // From the middle of March 1 to noon on March 10 is nine days, for nine plays.
    let history = try make(
      snapshots: ["2020-03-01T00:00:00Z", "2020-03-11T00:00:00Z"],
      rows: [("2020-03-10T12:00:00Z", 10, 1)])
    let calendar = history.yearCalendar(of: 2020, estimate: true)
    #expect(calendar.isEstimated && calendar.undated == 0)
    #expect(abs(try day(calendar, 3, 1).estimatedPlays - 0.5) < 1e-9)
    #expect(abs(try day(calendar, 3, 5).estimatedPlays - 1) < 1e-9)
    let tenth = try day(calendar, 3, 10)
    #expect(tenth.plays == 1 && abs(tenth.estimatedPlays - 0.5) < 1e-9)
    #expect(abs(calendar.estimatedPlays - 9) < 1e-9)
    #expect(calendar.daysWithPlays == 10 && abs(calendar.busiestDay - 1.5) < 1e-9)
    // Without the estimate, the plays are in no day.
    let dated = history.yearCalendar(of: 2020)
    #expect(!dated.isEstimated && dated.undated == 9 && dated.estimatedPlays == 0)
  }

  @Test func snapshotsTooFarApartAreInNoDay() throws {
    let history = try make(
      snapshots: ["2020-01-01T00:00:00Z", "2020-03-01T00:00:00Z"],
      rows: [("2020-02-28T12:00:00Z", 5, 1)])
    let calendar = history.yearCalendar(of: 2020, estimate: true)
    #expect(calendar.isEstimated && calendar.undated == 4 && calendar.estimatedPlays == 0)
  }

  @Test func aSpanIntoTheYearBeforeIsSharedByBothCalendars() throws {
    // From the middle of December 25 to noon on January 3 is nine days: six and a half of 2019.
    let history = try make(
      snapshots: ["2019-12-25T00:00:00Z", "2020-01-04T00:00:00Z"],
      rows: [("2020-01-03T12:00:00Z", 10, 1)])
    let before = history.yearCalendar(of: 2019, estimate: true)
    #expect(abs(before.estimatedPlays - 6.5) < 1e-9 && before.undated == 0)
    let after = history.yearCalendar(of: 2020, estimate: true)
    #expect(abs(after.estimatedPlays - 2.5) < 1e-9 && after.undated == 0)
  }

  @Test func aRowWithNoSpanHasItsPlaysAtItsDatedPlay() throws {
    // The song was added after its dated play, so its plays have no start.
    let history = try make(
      added: "2020-03-10T13:00:00Z", snapshots: ["2020-03-01T00:00:00Z", "2020-03-11T00:00:00Z"],
      rows: [("2020-03-10T12:00:00Z", 5, 1)])
    let calendar = history.yearCalendar(of: 2020, estimate: true)
    #expect(try day(calendar, 3, 10).estimatedPlays == 4 && calendar.undated == 0)
  }

  @Test func aYearToDateHasTheEstimateOfItsDays() throws {
    let history = try make(
      snapshots: ["2020-03-01T00:00:00Z", "2020-03-11T00:00:00Z"],
      rows: [("2020-03-10T12:00:00Z", 10, 1)])
    let now = try #require("2030-01-01T00:00:00Z".iso8601Date)
    let result = history.yearsToDate(
      through: MonthDay(month: 3, day: 5), now: now, estimate: true)
    #expect(result.isEstimated)
    let year = try #require(result.years.first)
    // Half of March 1 and March 2 through 5, and the dated play is after the window.
    #expect(year.plays == 0 && abs(year.estimatedPlays - 4.5) < 1e-9 && year.undatedShare == 0)
    let dated = history.yearsToDate(through: MonthDay(month: 3, day: 5), now: now)
    #expect(!dated.isEstimated && dated.years.first?.estimatedPlays == 0)
  }
}

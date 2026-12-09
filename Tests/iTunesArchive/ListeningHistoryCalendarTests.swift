//
//  ListeningHistoryCalendarTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryCalendarTests {
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
  private static let songs = [
    ListeningHistory.Song(id: "1", name: "a1", duration: 1000, artist: 0, album: 0)
  ]
  private static let albums = [ListeningHistory.Album(name: "First", owner: 0, compilation: false)]

  /// Rows `(time, plays)` in the order of time.
  private func make(_ rows: [(String, Int)], in zone: TimeZone = .gmt) throws -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone), songs: Self.songs, albums: Self.albums, artists: ["Alpha"],
      snapshotDates: [])
    for (time, plays) in rows.sorted(by: { $0.0 < $1.0 }) {
      builder.append(date: try #require(time.iso8601Date), song: 0, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private func day(_ calendar: YearCalendar, _ month: Int, _ day: Int) throws -> CalendarDay {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = .gmt
    let date = try #require(
      gregorian.date(from: DateComponents(year: calendar.year, month: month, day: day)))
    return try #require(calendar.days.first { $0.date == date })
  }

  @Test func aYearHasAllItsDaysAndALeapYearHasOneMore() throws {
    let history = try make([("2023-05-01T10:00:00Z", 1), ("2024-05-01T10:00:00Z", 1)])
    #expect(history.yearCalendar(of: 2023).days.count == 365)
    #expect(history.yearCalendar(of: 2024).days.count == 366)
    #expect(history.yearCalendar(of: 2024).days.first?.date == "2024-01-01T00:00:00Z".iso8601Date)
  }

  @Test func eachDayHasItsDatedPlays() throws {
    let history = try make([
      ("2025-03-09T10:00:00Z", 1), ("2025-03-09T12:00:00Z", 3), ("2025-03-10T10:00:00Z", 1),
    ])
    let calendar = history.yearCalendar(of: 2025)
    #expect(try day(calendar, 3, 9).plays == 2)
    #expect(try day(calendar, 3, 10).plays == 1)
    #expect(try day(calendar, 3, 11).plays == 0)
    // The plays with no time are of the year and in no day.
    #expect(calendar.undated == 2)
    #expect(calendar.datedPlays == 3 && calendar.daysWithPlays == 2 && calendar.busiestDay == 2)
  }

  @Test func aDayStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 16:00 UTC on March 9 is March 10 in Tokyo.
    let history = try make([("2025-03-09T16:00:00Z", 1)], in: Self.tokyo)
    let calendar = history.yearCalendar(of: 2025)
    let march9 = try #require(calendar.days.first { $0.date == "2025-03-08T15:00:00Z".iso8601Date })
    let march10 = try #require(
      calendar.days.first { $0.date == "2025-03-09T15:00:00Z".iso8601Date })
    #expect(march9.plays == 0 && march10.plays == 1)
  }

  @Test func theDayThatIsNotOverIsPartialAndTheDaysAfterItHaveNotHappened() throws {
    let history = try make([("2025-03-05T10:00:00Z", 1)])
    let now = try #require("2025-03-07T12:00:00Z".iso8601Date)
    let calendar = history.yearCalendar(of: 2025, now: now)
    #expect(calendar.partialDay == 31 + 28 + 6)
    #expect(!calendar.isFuture(31 + 28 + 6) && calendar.isFuture(31 + 28 + 7))
    #expect(!calendar.isFuture(0))
    // After the year, no day is partial or in the future.
    let after = history.yearCalendar(
      of: 2025, now: try #require("2026-01-01T00:00:00Z".iso8601Date))
    #expect(after.partialDay == nil && !after.isFuture(364))
  }

  @Test func aYearWithNoPlaysStillHasItsDays() throws {
    let history = try make([("2025-03-05T10:00:00Z", 1)])
    let calendar = history.yearCalendar(of: 2019)
    #expect(calendar.days.count == 365 && calendar.datedPlays == 0 && calendar.undated == 0)
    let empty = ListeningHistory(policy: .all(timeZone: .gmt)).yearCalendar(of: 2025)
    #expect(empty.days.count == 365 && empty.busiestDay == 0 && empty.daysWithPlays == 0)
  }
}

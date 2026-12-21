//
//  ListeningHistoryAdditionsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The songs added each year and so far this year (RFC 0008, Step 7).
struct ListeningHistoryAdditionsTests {
  /// Songs 0 and 1 are by artist 0 on album 0, song 2 is by artist 0 on album 1, and song 3 is by
  /// artist 1 on album 2.
  private func history(_ rows: [(String, Int)], timeZone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    let songs = [(0, 0), (0, 0), (0, 1), (1, 2)].enumerated().map { index, owner in
      ListeningHistory.Song(
        id: String(index), name: "S\(index)", duration: 60_000 * (index + 1), artist: owner.0,
        album: owner.1)
    }
    let albums = [0, 0, 1].map { ListeningHistory.Album(name: "A", owner: $0, compilation: false) }
    var builder = ListeningHistory.Builder(
      additionsIn: timeZone, songs: songs, albums: albums, artists: ["X", "Y"])
    for (date, song) in rows {
      builder.appendAddition(date: try #require(date.iso8601Date), song: song)
    }
    return builder.finish()
  }

  @Test func eachYearCountsItsSongsAndTheAlbumsAndArtistsThatAreNew() throws {
    let years = try history([
      ("2003-05-01T00:00:00Z", 0), ("2003-06-01T00:00:00Z", 1), ("2005-01-01T00:00:00Z", 2),
      ("2005-02-01T00:00:00Z", 3),
    ]).yearsAdded()
    #expect(
      years == [
        YearAdditions(year: 2003, songs: 2, albums: 1, newArtists: 1, duration: 180_000),
        // A year with none is there, with nothing.
        YearAdditions(year: 2004, songs: 0, albums: 0, newArtists: 0, duration: 0),
        // Album 1 is new, though its artist is not.
        YearAdditions(year: 2005, songs: 2, albums: 2, newArtists: 1, duration: 420_000),
      ])
  }

  @Test func theYearIsInTheTimeZoneOfTheHistory() throws {
    // 2004 in UTC, and still 2003 in Los Angeles.
    let rows = [("2004-01-01T05:00:00Z", 0)]
    #expect(try history(rows).yearsAdded().map(\.year) == [2004])
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(try history(rows, timeZone: pacific).yearsAdded().map(\.year) == [2003])
  }

  @Test func anEmptyHistoryHasNoYears() throws {
    let empty = try history([])
    #expect(empty.yearsAdded().isEmpty && empty.addedSoFar() == nil)
  }

  @Test func soFarIsThisYearUntilNowAndTheSameDaysOfLastYear() throws {
    let history = try history([
      ("2024-01-10T00:00:00Z", 0), ("2024-03-01T00:00:00Z", 1), ("2024-03-02T00:00:00Z", 2),
      ("2025-02-01T00:00:00Z", 3),
    ])
    let now = try #require("2025-03-01T12:00:00Z".iso8601Date)
    #expect(
      history.addedSoFar(now: now) == AdditionsSoFar(year: 2025, songs: 1, lastYearSongs: 2))
  }

  @Test func soFarIsNilBeforeTheFirstSong() throws {
    let history = try history([("2024-01-10T00:00:00Z", 0)])
    #expect(history.addedSoFar(now: try #require("2020-01-01T00:00:00Z".iso8601Date)) == nil)
  }

  // MARK: Bulk days

  /// A history of `counts[i]` songs added on day `i` after `start`, each at noon UTC. Every song is
  /// its own, on one album, by one artist.
  private func days(_ counts: [Int], from start: String = "2003-12-15T12:00:00Z") throws
    -> ListeningHistory
  {
    let total = counts.reduce(0, +)
    let songs = (0..<total).map {
      ListeningHistory.Song(id: String($0), name: "S", duration: 1000, artist: 0, album: 0)
    }
    var builder = ListeningHistory.Builder(
      additionsIn: .gmt, songs: songs,
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
    let first = try #require(start.iso8601Date)
    var song = 0
    for (day, count) in counts.enumerated() {
      for _ in 0..<count {
        builder.appendAddition(date: first.addingTimeInterval(Double(day) * 86_400), song: song)
        song += 1
      }
    }
    return builder.finish()
  }

  @Test func theFirstImportIsInBulk() throws {
    // The import, an album, then a run of ripping that is more than 2% of the library each day.
    let history = try days([3_700, 12, 0, 150, 99])
    #expect(history.bulkDays().map(\.songs) == [3_700, 150])
    let day = try #require("2003-12-15T00:00:00Z".iso8601Date)
    #expect(history.bulkDays().first?.day == day)
  }

  @Test func aBigDayInALargeLibraryIsNotInBulk() throws {
    // 300 songs is at least 100, but less than 2% of the 20,000 before it (400). The next day has
    // 20,300 before it, so it needs 406, and 500 is enough.
    let history = try days([20_000, 300, 500])
    #expect(history.bulkDays().map(\.songs) == [20_000, 500])
  }

  @Test func aDayOfFewerThanAHundredIsNeverInBulk() throws {
    #expect(try days([99]).bulkDays().isEmpty)
    #expect(try days([100]).bulkDays().map(\.songs) == [100])
  }

  @Test func aDayIsInTheTimeZoneOfTheHistory() throws {
    // 120 songs, one a minute from 23:00 UTC: two days of 60 in UTC, and one day of 120 from 01:00
    // in Paris, which is 2 hours ahead in May.
    func history(in timeZone: TimeZone) throws -> ListeningHistory {
      var builder = ListeningHistory.Builder(
        additionsIn: timeZone,
        songs: (0..<120).map {
          ListeningHistory.Song(id: String($0), name: "S", duration: 1000, artist: 0, album: 0)
        },
        albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"])
      let start = try #require("2010-05-01T23:00:00Z".iso8601Date)
      for song in 0..<120 {
        builder.appendAddition(date: start.addingTimeInterval(Double(song) * 60), song: song)
      }
      return builder.finish()
    }
    #expect(try history(in: .gmt).bulkDays().isEmpty)
    let paris = try #require(TimeZone(identifier: "Europe/Paris"))
    #expect(try history(in: paris).bulkDays().map(\.songs) == [120])
  }

  // MARK: The calendar

  @Test func eachDayHasItsSongsAndTheAlbumsThatAreNew() throws {
    let history = try history([
      ("2004-12-31T10:00:00Z", 0), ("2005-01-01T10:00:00Z", 1), ("2005-01-01T11:00:00Z", 2),
      ("2005-01-03T10:00:00Z", 3),
    ])
    let calendar = history.addedCalendar(
      of: 2005, now: try #require("2006-01-01T00:00:00Z".iso8601Date))
    #expect(calendar.year == 2005 && calendar.days.count == 365 && calendar.partialDay == nil)
    // Album 0 came in 2004, so January 1 has only album 1 as new.
    #expect(calendar.days[0] == AddedDay(date: calendar.days[0].date, songs: 2, albums: 1))
    #expect(calendar.days[1].songs == 0 && calendar.days[1].albums == 0)
    #expect(calendar.days[2].songs == 1 && calendar.days[2].albums == 1)
    #expect(calendar.songs == 3 && calendar.daysWithSongs == 2)
    #expect(calendar.days.allSatisfy { !$0.bulk })
  }

  @Test func theDayOfNowIsPartialAndTheDaysAfterItHaveNotHappened() throws {
    let history = try history([("2025-03-01T10:00:00Z", 0)])
    let calendar = history.addedCalendar(
      of: 2025, now: try #require("2025-03-02T12:00:00Z".iso8601Date))
    #expect(calendar.partialDay == 60)
    #expect(!calendar.isFuture(60) && calendar.isFuture(61))
  }

  @Test func theCalendarDayIsInTheTimeZoneOfTheHistory() throws {
    // March 2 in UTC, and still March 1 in Los Angeles.
    let rows = [("2025-03-02T05:00:00Z", 0)]
    let now = try #require("2026-01-01T00:00:00Z".iso8601Date)
    #expect(try history(rows).addedCalendar(of: 2025, now: now).days[60].songs == 1)
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(
      try history(rows, timeZone: pacific).addedCalendar(of: 2025, now: now).days[59].songs == 1)
  }

  @Test func theDaysAddedInBulkAreMarkedAndLeftOutOfTheBusiestDay() throws {
    let calendar = try days([3_700, 12, 0, 150, 99], from: "2004-01-01T12:00:00Z")
      .addedCalendar(of: 2004, now: try #require("2005-01-01T00:00:00Z".iso8601Date))
    #expect(calendar.days.prefix(5).map(\.bulk) == [true, false, false, true, false])
    #expect(calendar.bulkDays.map(\.songs) == [3_700, 150])
    #expect(calendar.busiestDay == 99)
    // Every song is on one album, which is new on the first day only.
    #expect(calendar.days.prefix(5).map(\.albums) == [1, 0, 0, 0, 0])
  }

  @Test func anEmptyHistoryHasACalendarOfNothing() throws {
    let calendar = try history([]).addedCalendar(
      of: 2025, now: try #require("2026-01-01T00:00:00Z".iso8601Date))
    #expect(calendar.days.count == 365 && calendar.songs == 0 && calendar.busiestDay == 0)
  }

  @Test func eachYearHasTheSongsOfItsBulkDays() throws {
    let years = try days([3_700, 12], from: "2003-12-31T12:00:00Z").yearsAdded()
    #expect(years.map(\.bulkSongs) == [3_700, 0])
    #expect(years.map(\.bulkDays) == [1, 0])
    #expect(years.map(\.songs) == [3_700, 12])
  }

  // MARK: On this date

  @Test func eachYearHasTheAlbumsOfTheSongsAddedOnTheDate() throws {
    let years = try history([
      ("2003-12-20T01:00:00Z", 0), ("2003-12-20T02:00:00Z", 3), ("2003-12-20T03:00:00Z", 1),
      ("2003-12-21T00:00:00Z", 2), ("2005-12-20T23:59:00Z", 2),
    ]).addedOn(month: 12, day: 20, limit: 5)
    // 2004 added none on the date, so it is not there.
    #expect(years.map(\.year) == [2003, 2005])
    #expect(years.map(\.songs) == [3, 1])
    #expect(years.map(\.albumCount) == [2, 1])
    // The album with the most songs is first.
    #expect(years[0].albums.map(\.id) == [0, 2])
    #expect(years[0].albums.map(\.songs) == [2, 1])
    #expect(years[0].albums.map(\.artist) == ["X", "Y"])
    #expect(years.allSatisfy { !$0.bulk })
  }

  @Test func theAlbumsAreLimitedButCounted() throws {
    let years = try history([
      ("2003-12-20T01:00:00Z", 0), ("2003-12-20T02:00:00Z", 2), ("2003-12-20T03:00:00Z", 3),
    ]).addedOn(month: 12, day: 20, limit: 1)
    #expect(years.map(\.albumCount) == [3])
    // A tie goes to the title, then to the index.
    #expect(years[0].albums.map(\.id) == [0])
  }

  @Test func februaryTwentyNineIsOnlyInLeapYears() throws {
    let history = try history([("2003-03-01T00:00:00Z", 0), ("2004-02-29T00:00:00Z", 1)])
    #expect(history.addedOn(month: 2, day: 29, limit: 5).map(\.year) == [2004])
  }

  @Test func theDateIsInTheTimeZoneOfTheHistory() throws {
    // December 21 in UTC, and still December 20 in Los Angeles.
    let rows = [("2003-12-21T05:00:00Z", 0)]
    #expect(try history(rows).addedOn(month: 12, day: 20, limit: 5).isEmpty)
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(
      try history(rows, timeZone: pacific).addedOn(month: 12, day: 20, limit: 5).map(\.year)
        == [2003])
  }

  @Test func aDateAddedInBulkSaysSo() throws {
    let rows =
      Array(repeating: ("2003-12-20T01:00:00Z", 0), count: 100) + [
        ("2004-12-20T01:00:00Z", 1)
      ]
    let years = try history(rows).addedOn(month: 12, day: 20, limit: 5)
    #expect(years.map(\.bulk) == [true, false])
  }

  @Test func anEmptyHistoryAddedNothingOnADate() throws {
    #expect(try history([]).addedOn(month: 12, day: 20, limit: 5).isEmpty)
  }

  // MARK: Months

  @Test func eachMonthCountsItsSongsAndTheAlbumsAndArtistsThatAreNew() throws {
    let months = try history([
      ("2002-12-31T00:00:00Z", 0), ("2003-01-05T00:00:00Z", 1), ("2003-03-01T00:00:00Z", 2),
      ("2003-03-02T00:00:00Z", 3), ("2004-01-01T00:00:00Z", 0),
    ]).addedMonths(of: 2003, now: try #require("2026-01-01T00:00:00Z".iso8601Date))
    #expect(months.year == 2003 && months.months.count == 12)
    #expect(months.months.map(\.month) == Array(1...12))
    #expect(months.months.prefix(3).map(\.songs) == [1, 0, 2])
    // Album 0 and artist 0 were first added in 2002.
    #expect(months.months[0].albums == 0 && months.months[0].newArtists == 0)
    // Albums 1 and 2 are new in March, and so is artist 1.
    #expect(months.months[2].albums == 2 && months.months[2].newArtists == 1)
    #expect(months.months[2].duration == 420_000)
    #expect(months.songs == 3)
    #expect(months.partialMonth == nil && months.firstMonth == nil)
    #expect(months.pastMonths.count == 12)
  }

  @Test func theMonthOfNowIsPartialAndTheFirstMonthIsKnown() throws {
    let now = try #require("2003-04-10T00:00:00Z".iso8601Date)
    let months = try history([("2003-02-01T00:00:00Z", 0)]).addedMonths(of: 2003, now: now)
    #expect(months.partialMonth == 4 && months.firstMonth == 2)
    #expect(months.pastMonths.map(\.month) == [1, 2, 3, 4])
  }

  @Test func theMonthIsInTheTimeZoneOfTheHistory() throws {
    // February in UTC, and still January in Los Angeles.
    let rows = [("2003-02-01T05:00:00Z", 0)]
    #expect(try history(rows).addedMonths(of: 2003).months[1].songs == 1)
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(try history(rows, timeZone: pacific).addedMonths(of: 2003).months[0].songs == 1)
  }

  @Test func aMonthHasTheSongsOfItsBulkDays() throws {
    let rows =
      Array(repeating: ("2003-01-04T01:00:00Z", 0), count: 100) + [("2003-02-01T00:00:00Z", 1)]
    let months = try history(rows).addedMonths(of: 2003)
    #expect(months.months.prefix(2).map(\.bulkSongs) == [100, 0])
    #expect(months.months.prefix(2).map(\.bulkDays) == [1, 0])
  }
}

//
//  ListeningHistoryWhenAddedTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The plays of each year by when their songs were added (RFC 0008, Step 7).
struct ListeningHistoryWhenAddedTests {
  /// Four songs, whose IDs are "0" to "3", on one album by one artist.
  private let songs = (0..<4).map {
    ListeningHistory.Song(id: String($0), name: "S\($0)", duration: 1000, artist: 0, album: 0)
  }
  private let albums = [ListeningHistory.Album(name: "A", owner: 0, compilation: false)]

  private func plays(_ rows: [(String, Int, Int)], timeZone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: timeZone), songs: songs, albums: albums, artists: ["X"],
      snapshotDates: [nil])
    for (date, song, count) in rows {
      builder.append(date: try #require(date.iso8601Date), song: song, plays: count, snapshot: 0)
    }
    return builder.finish()
  }

  /// The songs added, each a song of `songs` by its index, so the IDs match.
  private func additions(_ rows: [(String, Int)], timeZone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      additionsIn: timeZone, songs: songs, albums: albums, artists: ["X"])
    for (date, song) in rows {
      builder.appendAddition(date: try #require(date.iso8601Date), song: song)
    }
    return builder.finish()
  }

  @Test func eachPlayIsOfASongAddedThatYearTheYearBeforeOrEarlier() throws {
    let added = try additions([
      ("2010-06-01T00:00:00Z", 0), ("2023-06-01T00:00:00Z", 1), ("2024-03-01T00:00:00Z", 2),
    ])
    let years = try plays([
      ("2024-01-10T00:00:00Z", 0, 1), ("2024-02-10T00:00:00Z", 1, 1),
      ("2024-04-10T00:00:00Z", 2, 1), ("2024-05-10T00:00:00Z", 2, 1),
      // Song 3 has no date added.
      ("2024-06-10T00:00:00Z", 3, 1),
    ]).playsByWhenAdded(added)
    #expect(
      years == [
        YearPlaysByAdded(
          year: 2024, addedThatYear: 2, addedYearBefore: 1, addedEarlier: 1, noDateAdded: 1)
      ])
    #expect(years[0].counted == 4)
    #expect(years[0].shares?.thatYear == 0.5)
  }

  @Test func onlyTheDatedPlayOfARowIsCounted() throws {
    let added = try additions([("2020-01-01T00:00:00Z", 0)])
    let years = try plays([("2021-05-01T00:00:00Z", 0, 30)]).playsByWhenAdded(added)
    #expect(years.map(\.counted) == [1])
    #expect(years.map(\.addedYearBefore) == [1])
  }

  @Test func theYearsRunFromTheFirstPlayToTheLastWithNoneMissing() throws {
    let added = try additions([("2020-01-01T00:00:00Z", 0)])
    let years = try plays([("2020-05-01T00:00:00Z", 0, 1), ("2023-05-01T00:00:00Z", 0, 1)])
      .playsByWhenAdded(added)
    #expect(years.map(\.year) == [2020, 2021, 2022, 2023])
    #expect(years.map(\.counted) == [1, 0, 0, 1])
    #expect(years.map(\.addedThatYear) == [1, 0, 0, 0])
    #expect(years.map(\.addedEarlier) == [0, 0, 0, 1])
    #expect(years[1].shares == nil)
  }

  @Test func aSongAddedAfterItsPlayIsCountedAsAddedThatYear() throws {
    // A date that Music reset can be after a play.
    let added = try additions([("2025-01-01T00:00:00Z", 0)])
    let years = try plays([("2024-05-01T00:00:00Z", 0, 1)]).playsByWhenAdded(added)
    #expect(years.map(\.addedThatYear) == [1])
  }

  @Test func theYearOfAPlayAndOfADateAddedIsInTheTimeZoneOfThePlays() throws {
    // Both are 2025 in UTC, and 2024 in Los Angeles. The additions are read in UTC.
    let added = try additions([("2025-01-01T05:00:00Z", 0)])
    let rows = [("2025-01-01T06:00:00Z", 0, 1)]
    #expect(try plays(rows).playsByWhenAdded(added).map(\.year) == [2025])
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let years = try plays(rows, timeZone: pacific).playsByWhenAdded(added)
    #expect(years.map(\.year) == [2024])
    #expect(years.map(\.addedThatYear) == [1])
  }

  @Test func noPlaysHaveNoYears() throws {
    let added = try additions([("2020-01-01T00:00:00Z", 0)])
    #expect(try plays([]).playsByWhenAdded(added).isEmpty)
  }

  @Test func eachMonthsPlaysAreOfSongsAddedWithinTheYearBeforeOrLongerAgo() throws {
    let added = try additions([
      ("2010-06-01T00:00:00Z", 0), ("2023-06-01T00:00:00Z", 1), ("2024-07-01T00:00:00Z", 2),
    ])
    let months = try plays([
      // Within the year before: added seven months before.
      ("2024-01-10T00:00:00Z", 1, 1),
      ("2024-03-15T00:00:00Z", 0, 1),
      // Song 3 has no date added.
      ("2024-03-20T00:00:00Z", 3, 1),
      // A song played before its date added, which was reset, is new. Only the dated play of a
      // row is counted.
      ("2024-04-01T00:00:00Z", 2, 30),
      // More than a year after song 1 was added.
      ("2024-06-10T00:00:00Z", 1, 1),
    ]).monthlyPlaysByWhenAdded(added)
    let starts = try [
      "2024-01-01T00:00:00Z", "2024-02-01T00:00:00Z", "2024-03-01T00:00:00Z",
      "2024-04-01T00:00:00Z", "2024-05-01T00:00:00Z", "2024-06-01T00:00:00Z",
    ].map { try #require($0.iso8601Date) }
    #expect(months.map(\.month) == starts)
    #expect(months.map(\.addedWithinYear) == [1, 0, 0, 1, 0, 0])
    #expect(months.map(\.addedLongerAgo) == [0, 0, 1, 0, 0, 1])
    #expect(months.map(\.noDateAdded) == [0, 0, 1, 0, 0, 0])
    #expect(months[0].newShare == 1 && months[1].newShare == nil && months[5].newShare == 0)
  }

  @Test func aMonthIsInTheTimeZoneOfTheHistory() throws {
    let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let added = try additions([("2020-01-01T00:00:00Z", 0)], timeZone: tokyo)
    // 20:00 UTC on January 31 is February 1 in Tokyo.
    let months = try plays([("2020-01-31T20:00:00Z", 0, 1)], timeZone: tokyo)
      .monthlyPlaysByWhenAdded(added)
    #expect(months.count == 1)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = tokyo
    #expect(months.map { calendar.component(.month, from: $0.month) } == [2])
  }

  @Test func noPlaysHaveNoMonths() throws {
    #expect(try plays([]).monthlyPlaysByWhenAdded(try additions([])).isEmpty)
  }
}

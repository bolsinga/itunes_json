//
//  ListeningHistoryOnThisDateTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryOnThisDateTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt

  // Song 0 and 1 are by artist 0 on album 0, song 2 is by artist 1 on the compilation, album 1.
  private static let songs = [
    ListeningHistory.Song(id: "1", name: "Alpha", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "2", name: "Beta", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "3", name: "Gamma", duration: 1000, artist: 1, album: 1),
  ]
  private static let albums = [
    ListeningHistory.Album(name: "First", owner: 0, compilation: false),
    ListeningHistory.Album(name: "Hits", owner: 2, compilation: true),
  ]
  private static let artists = ["Band", "Other", "Various Artists"]

  /// Rows `(time, song, plays)` in the order given, which is the order of time.
  private func history(_ rows: [(String, Int, Int)], in zone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone), songs: Self.songs, albums: Self.albums,
      artists: Self.artists, snapshotDates: [nil])
    for (time, song, plays) in rows {
      builder.append(date: try #require(time.iso8601Date), song: song, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  private let rows = [
    ("2022-12-06T10:00:00Z", 0, 1), ("2022-12-06T11:00:00Z", 1, 1),
    ("2022-12-06T12:00:00Z", 0, 1), ("2022-12-07T10:00:00Z", 2, 1),
    ("2024-12-06T09:00:00Z", 2, 3), ("2024-12-06T09:30:00Z", 2, 1),
  ]

  @Test func eachYearFromTheFirstToTheLastIsThere() throws {
    let years = try history(rows).playsOn(month: 12, day: 6, by: .artist, limit: 5)
    #expect(years.map(\.year) == [2022, 2023, 2024])
    #expect(years.map(\.plays) == [3, 0, 2])
    #expect(years[1].items.isEmpty)
  }

  @Test func theMostPlayedOfADateIsFirst() throws {
    let years = try history(rows).playsOn(month: 12, day: 6, by: .song, limit: 5)
    #expect(years[0].items.map(\.title) == ["Alpha", "Beta"])
    #expect(years[0].items.map(\.plays) == [2, 1])
    #expect(years[0].items[0].artist == "Band" && years[0].items[0].album == "First")
  }

  @Test func artistsAndAlbumsAddTheirSongs() throws {
    let history = try history(rows)
    let artists = history.playsOn(month: 12, day: 6, by: .artist, limit: 5)
    #expect(artists[0].items.map(\.title) == ["Band"] && artists[0].items[0].plays == 3)
    let albums = history.playsOn(month: 12, day: 6, by: .album, limit: 5)
    #expect(albums[0].items[0].title == "First" && albums[0].items[0].artist == "Band")
    // A compilation has no artist.
    #expect(albums[2].items[0].title == "Hits" && albums[2].items[0].artist == nil)
  }

  @Test func theLimitAndTheOrderOfTies() throws {
    let tie = [
      ("2022-12-06T10:00:00Z", 1, 1), ("2022-12-06T11:00:00Z", 0, 1),
      ("2022-12-06T12:00:00Z", 2, 1),
    ]
    let years = try history(tie).playsOn(month: 12, day: 6, by: .song, limit: 2)
    // Equal plays go by the title.
    #expect(years[0].items.map(\.title) == ["Alpha", "Beta"])
    #expect(try history(tie).playsOn(month: 12, day: 6, by: .song, limit: 0)[0].items.isEmpty)
  }

  @Test func aDateIsOfTheZone() throws {
    // 03:00 UTC on December 7 is 19:00 on December 6 in Los Angeles.
    let rows = [("2022-12-07T03:00:00Z", 0, 1)]
    let utc = try history(rows).playsOn(month: 12, day: 6, by: .artist, limit: 5)
    #expect(utc[0].plays == 0)
    let pacific = try history(rows, in: Self.pacific).playsOn(
      month: 12, day: 6, by: .artist, limit: 5)
    #expect(pacific[0].plays == 1)
  }

  @Test func theFirstAndLastMomentsOfADayAreOfThatDay() throws {
    let rows = [
      ("2022-12-05T23:59:59Z", 0, 1), ("2022-12-06T00:00:00Z", 0, 1),
      ("2022-12-06T23:59:59Z", 0, 1), ("2022-12-07T00:00:00Z", 0, 1),
    ]
    #expect(try history(rows).playsOn(month: 12, day: 6, by: .artist, limit: 5)[0].plays == 2)
  }

  @Test func februaryTwentyNinthIsOnlyOfLeapYears() throws {
    let rows = [
      ("2023-02-28T10:00:00Z", 0, 1), ("2024-02-29T10:00:00Z", 0, 1),
      ("2025-03-01T10:00:00Z", 0, 1),
    ]
    let years = try history(rows).playsOn(month: 2, day: 29, by: .artist, limit: 5)
    #expect(years.map(\.year) == [2024])
    #expect(years[0].plays == 1)
  }

  @Test func theUndatedShareIsOfTheWholeYear() throws {
    // 2022 has 3 dated plays and 2 more that have no time: 3 + 2 = 5, 40% of them undated.
    let rows = [
      ("2022-12-06T10:00:00Z", 0, 3), ("2022-12-06T11:00:00Z", 1, 1),
      ("2022-12-06T12:00:00Z", 0, 1),
    ]
    let years = try history(rows).playsOn(month: 12, day: 6, by: .artist, limit: 5)
    #expect(years[0].plays == 3)
    #expect(abs(years[0].undatedShare - 0.4) < 1e-9)
  }

  @Test func anEmptyHistoryHasNoYears() {
    let empty = ListeningHistory(policy: .all(timeZone: .gmt))
    #expect(empty.playsOn(month: 12, day: 6, by: .artist, limit: 5).isEmpty)
  }
}

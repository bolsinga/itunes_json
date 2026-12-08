//
//  ListeningHistoryMonthGridTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryMonthGridTests {
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

  // Artists 0 "Alpha", 1 "Beta", 2 "Gamma". Songs 0 and 1 are Alpha's, song 2 is Beta's and song 3
  // is Gamma's.
  private static let artists = ["Alpha", "Beta", "Gamma"]
  private static let albums = [
    ListeningHistory.Album(name: "First", owner: 0, compilation: false),
    ListeningHistory.Album(name: "Second", owner: 1, compilation: false),
    ListeningHistory.Album(name: "Third", owner: 2, compilation: true),
  ]
  private static let songs = [
    ListeningHistory.Song(id: "1", name: "a1", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "2", name: "a2", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "3", name: "b1", duration: 1000, artist: 1, album: 1),
    ListeningHistory.Song(id: "4", name: "g1", duration: 1000, artist: 2, album: 2),
  ]

  /// Rows `(time, song, plays)` in the order of time.
  private func history(_ rows: [(String, Int, Int)], in zone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: zone), songs: Self.songs, albums: Self.albums,
      artists: Self.artists, snapshotDates: [nil])
    for (time, song, plays) in rows.sorted(by: { $0.0 < $1.0 }) {
      builder.append(date: try #require(time.iso8601Date), song: song, plays: plays, snapshot: 0)
    }
    return builder.finish()
  }

  @Test func eachRowHasItsPlaysInEachMonthOfTheYear() throws {
    // Alpha: 2 in January, 1 in March. Beta: 3 in February. Gamma: 1 in March. 2023 is not counted.
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 1, 1),
      ("2024-03-04T10:00:00Z", 0, 1), ("2024-02-02T10:00:00Z", 2, 1),
      ("2024-02-03T10:00:00Z", 2, 1), ("2024-02-04T10:00:00Z", 2, 1),
      ("2024-03-05T10:00:00Z", 3, 1), ("2023-05-01T10:00:00Z", 3, 1),
    ])
    let grid = history.monthGrid(in: 2024, by: .artist, limit: 5)
    #expect(grid.rows.map(\.title) == ["Alpha", "Beta", "Gamma"])
    #expect(grid.rows[0].months == [2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    #expect(grid.rows[1].months == [0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    #expect(grid.rows.map(\.totalPlays) == [3, 3, 1])
    #expect(grid.monthTotals == [2, 3, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    #expect(grid.datedPlays == 7 && grid.year == 2024)
  }

  @Test func theRowsAreTheMostPlayedOfTheYearAndTiesGoToTheTitle() throws {
    // Beta and Gamma each have 1 play and Alpha has 2.
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 1, 1),
      ("2024-02-02T10:00:00Z", 2, 1), ("2024-02-03T10:00:00Z", 3, 1),
    ])
    #expect(
      history.monthGrid(in: 2024, by: .artist, limit: 2).rows.map(\.title) == ["Alpha", "Beta"])
    #expect(history.monthGrid(in: 2024, by: .artist, limit: 10).rows.map(\.title).count == 3)
  }

  @Test func theTotalsOfTheMonthsAreOfAllTheItemsAndNotOnlyOfTheRows() throws {
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 0, 1),
      ("2024-01-04T10:00:00Z", 2, 1), ("2024-01-05T10:00:00Z", 3, 1),
    ])
    let grid = history.monthGrid(in: 2024, by: .artist, limit: 1)
    #expect(grid.rows.map(\.title) == ["Alpha"])
    #expect(grid.monthTotals[0] == 4)
    #expect(grid.rows[0].months[0] == 2)
  }

  @Test func albumsAreRowsToo() throws {
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 1, 1),
      ("2024-01-04T10:00:00Z", 3, 1),
    ])
    let grid = history.monthGrid(in: 2024, by: .album, limit: 5)
    // The first album has two plays. The third is a compilation, so it has no artist.
    #expect(grid.rows.map(\.title) == ["First", "Third"])
    #expect(grid.rows[0].artist == "Alpha" && grid.rows[1].artist == nil)
  }

  @Test func aMonthStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 23:30 UTC on January 31 is February in Tokyo.
    let rows = [("2024-01-31T23:30:00Z", 0, 1), ("2024-02-10T10:00:00Z", 0, 1)]
    let utc = try history(rows).monthGrid(in: 2024, by: .artist, limit: 1)
    #expect(utc.monthTotals.prefix(2) == [1, 1])
    let tokyo = try history(rows, in: Self.tokyo).monthGrid(in: 2024, by: .artist, limit: 1)
    #expect(tokyo.monthTotals.prefix(2) == [0, 2])
    #expect(tokyo.rows[0].months.prefix(2) == [0, 2])
  }

  @Test func thePlaysWithNoTimeAreOfTheYearAndInNoMonth() throws {
    // January has 1 dated play and 3 more with no time.
    let history = try history([("2024-01-05T10:00:00Z", 0, 4), ("2024-02-05T10:00:00Z", 2, 1)])
    let grid = history.monthGrid(in: 2024, by: .artist, limit: 5)
    #expect(grid.undated == 3)
    #expect(grid.monthTotals.prefix(2) == [1, 1])
    #expect(grid.datedPlays == 2)
  }

  @Test func theMonthThatIsNotOverIsPartial() throws {
    let history = try history([("2026-03-05T10:00:00Z", 0, 1)])
    let during = try #require("2026-03-10T00:00:00Z".iso8601Date)
    let after = try #require("2027-01-10T00:00:00Z".iso8601Date)
    #expect(history.monthGrid(in: 2026, by: .artist, limit: 1, now: during).partialMonth == 3)
    #expect(history.monthGrid(in: 2026, by: .artist, limit: 1, now: after).partialMonth == nil)
  }

  @Test func aYearWithNoPlaysAndNoLimitHaveNoRows() throws {
    let history = try history([("2024-01-05T10:00:00Z", 0, 1)])
    let empty = history.monthGrid(in: 2019, by: .artist, limit: 5)
    #expect(empty.rows.isEmpty && empty.monthTotals == [Int](repeating: 0, count: 12))
    #expect(history.monthGrid(in: 2024, by: .artist, limit: 0).rows.isEmpty)
    #expect(history.monthGrid(in: 2024, by: .artist, limit: -1).rows.isEmpty)
  }

  @Test func theRowsAddUpToTheirTotalAndNeverPassTheMonth() throws {
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 2, 1),
      ("2024-02-02T10:00:00Z", 3, 1), ("2024-02-03T10:00:00Z", 0, 1),
    ])
    let grid = history.monthGrid(in: 2024, by: .artist, limit: 2)
    for row in grid.rows { #expect(row.months.reduce(0, +) == row.totalPlays) }
    for month in 0..<12 {
      #expect(grid.rows.map { $0.months[month] }.reduce(0, +) <= grid.monthTotals[month])
    }
  }

  @Test func theMonthsOfOverTimeAreTheSameAsBefore() throws {
    let history = try history([
      ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 2, 1),
      ("2024-02-02T10:00:00Z", 2, 1),
    ])
    let ranking = history.rankingOverTime(by: .artist, limit: 2, scope: .months(year: 2024))
    #expect(ranking.periods.map(\.month) == (1...12).map { $0 })
    #expect(ranking.items.map(\.title) == ["Beta", "Alpha"])
    #expect(ranking.items[0].ranks.prefix(2).map(\.rank) == [2, 1])
    #expect(ranking.items[1].ranks.prefix(2).map(\.rank) == [1, nil])
  }
}

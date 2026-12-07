//
//  ListeningHistoryRankingTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryRankingTests {
  private static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

  // Artists 0 "Alpha", 1 "Beta", 2 "Gamma", 3 "Delta". Songs 0 and 1 are Alpha's on album 0 (two
  // discs of one album), song 2 is Beta's, song 3 is Gamma's, song 4 is Delta's.
  private static let artists = ["Alpha", "Beta", "Gamma", "Delta"]
  private static let albums = [
    ListeningHistory.Album(name: "First", owner: 0, compilation: false),
    ListeningHistory.Album(name: "Second", owner: 1, compilation: false),
    ListeningHistory.Album(name: "Third", owner: 2, compilation: false),
    ListeningHistory.Album(name: "Fourth", owner: 3, compilation: false),
  ]
  private static let songs = [
    ListeningHistory.Song(id: "1", name: "a1", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "2", name: "a2", duration: 1000, artist: 0, album: 0),
    ListeningHistory.Song(id: "3", name: "b1", duration: 1000, artist: 1, album: 1),
    ListeningHistory.Song(id: "4", name: "g1", duration: 1000, artist: 2, album: 2),
    ListeningHistory.Song(id: "5", name: "d1", duration: 1000, artist: 3, album: 3),
  ]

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

  private func plays(_ year: Int, _ song: Int, _ count: Int) -> [(String, Int, Int)] {
    (0..<count).map { ("\(year)-03-\(String(format: "%02d", $0 + 1))T10:00:00Z", song, 1) }
  }

  private func rows(_ parts: [(String, Int, Int)]...) -> [(String, Int, Int)] {
    parts.flatMap { $0 }.sorted { $0.0 < $1.0 }
  }

  @Test func theLeadersAreTheMostPlayedOfTheWholeRangeAndRankInEveryYear() throws {
    // 2020: Alpha 3, Beta 5, Gamma 1. 2021: Alpha 6, Beta 1, Gamma 2, Delta 4.
    let history = try history(
      rows(
        plays(2020, 0, 3), plays(2020, 2, 5), plays(2020, 3, 1), plays(2021, 0, 6),
        plays(2021, 2, 1), plays(2021, 3, 2), plays(2021, 4, 4)))
    let ranking = history.rankingOverTime(by: .artist, limit: 2)
    // Alpha has 9 plays, Beta 6, Delta 4, Gamma 3.
    #expect(ranking.items.map(\.title) == ["Alpha", "Beta"])
    #expect(ranking.items.map(\.totalPlays) == [9, 6])
    #expect(ranking.periods.map(\.year) == [2020, 2021])
    // Alpha was second in 2020 and first in 2021. Beta was first, then fourth: among all the
    // artists, not among the two that are shown.
    #expect(ranking.items[0].ranks.map(\.rank) == [2, 1])
    #expect(ranking.items[1].ranks.map(\.rank) == [1, 4])
    #expect(ranking.items[1].ranks.map(\.plays) == [5, 1])
  }

  @Test func anItemWithNoDatedPlaysInAYearHasNoRank() throws {
    let history = try history(rows(plays(2020, 0, 2), plays(2021, 2, 1), plays(2022, 0, 1)))
    let ranking = history.rankingOverTime(by: .artist, limit: 2)
    let alpha = try #require(ranking.items.first { $0.title == "Alpha" })
    #expect(alpha.ranks.map(\.rank) == [1, nil, 1])
    #expect(alpha.ranks.map(\.plays) == [2, 0, 1])
  }

  @Test func everyYearOfTheRangeIsThereEvenWhenItHasNoPlays() throws {
    let history = try history(rows(plays(2015, 0, 1), plays(2018, 0, 1)))
    let ranking = history.rankingOverTime(by: .artist, limit: 1)
    #expect(ranking.periods.map(\.year) == [2015, 2016, 2017, 2018])
    #expect(ranking.items[0].ranks.map(\.rank) == [1, nil, nil, 1])
  }

  @Test func equalPlaysAreOrderedByTheTitleAndThenTheIndex() throws {
    // One play each: Delta before Gamma by the title, whichever was played first.
    let history = try history(
      rows(plays(2020, 3, 1), plays(2020, 4, 1), plays(2020, 2, 1)))
    let ranking = history.rankingOverTime(by: .artist, limit: 3)
    #expect(ranking.items.map(\.title) == ["Beta", "Delta", "Gamma"])
    #expect(ranking.items.map { $0.ranks[0].rank } == [1, 2, 3])
  }

  @Test func theDiscsOfAnAlbumAreCountedTogether() throws {
    // Songs 0 and 1 are on one album: 2 + 2 = 4 plays beat Beta's 3.
    let history = try history(
      rows(plays(2020, 0, 2), plays(2020, 1, 2), plays(2020, 2, 3)))
    let ranking = history.rankingOverTime(by: .album, limit: 2)
    #expect(ranking.items.map(\.title) == ["First", "Second"])
    #expect(ranking.items[0].totalPlays == 4)
    #expect(ranking.items[0].artist == "Alpha")
  }

  @Test func artistsAndAlbumsCanRankTheSameRowsDifferently() throws {
    // Alpha has 4 plays on one album and Beta 3 on one: the same order here, with other names.
    let history = try history(rows(plays(2020, 0, 2), plays(2020, 1, 2), plays(2020, 2, 3)))
    #expect(history.rankingOverTime(by: .artist, limit: 1).items[0].title == "Alpha")
    #expect(history.rankingOverTime(by: .album, limit: 1).items[0].title == "First")
    #expect(history.rankingOverTime(by: .song, limit: 1).items[0].title == "b1")
  }

  @Test func theLeadersDoNotDependOnTheLimit() throws {
    let history = try history(
      rows(plays(2020, 0, 4), plays(2020, 2, 3), plays(2020, 3, 2), plays(2020, 4, 1)))
    let one = history.rankingOverTime(by: .artist, limit: 1).items.map(\.title)
    let three = history.rankingOverTime(by: .artist, limit: 3).items.map(\.title)
    #expect(one == Array(three.prefix(1)))
    #expect(three == ["Alpha", "Beta", "Gamma"])
  }

  @Test func aYearStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 23:30 UTC on December 31 is 2024 in Tokyo and 2023 in UTC.
    let rows = [("2023-12-31T23:30:00Z", 0, 1), ("2024-06-01T10:00:00Z", 0, 1)]
    let utc = try history(rows).rankingOverTime(by: .artist, limit: 1)
    #expect(utc.items[0].ranks.map(\.plays) == [1, 1])
    let tokyo = try history(rows, in: Self.tokyo).rankingOverTime(by: .artist, limit: 1)
    #expect(tokyo.periods.map(\.year) == [2024])
    #expect(tokyo.items[0].ranks.map(\.plays) == [2])
  }

  @Test func theShareOfPlaysWithNoTimeIsOfTheYear() throws {
    // 2020: 3 dated plays and 2 more with no time.
    let history = try history([
      ("2020-01-01T10:00:00Z", 0, 3), ("2020-02-01T10:00:00Z", 1, 1),
      ("2020-03-01T10:00:00Z", 2, 1),
    ])
    let year = try #require(history.rankingOverTime(by: .artist, limit: 3).periods.first)
    #expect(abs(year.undatedShare - 0.4) < 1e-9)
  }

  @Test func theLastYearIsPartialOnlyWhileItIsNotOver() throws {
    let history = try history(rows(plays(2025, 0, 1), plays(2026, 0, 1)))
    let during = try #require("2026-06-01T00:00:00Z".iso8601Date)
    let after = try #require("2027-02-01T00:00:00Z".iso8601Date)
    #expect(history.rankingOverTime(by: .artist, limit: 1, now: during).partialPeriod?.year == 2026)
    #expect(history.rankingOverTime(by: .artist, limit: 1, now: after).partialPeriod == nil)
  }

  @Test func noLimitAndNoPlaysHaveNothing() throws {
    let history = try history(rows(plays(2020, 0, 1)))
    #expect(history.rankingOverTime(by: .artist, limit: 0).items.isEmpty)
    #expect(history.rankingOverTime(by: .artist, limit: -1).periods.isEmpty)
    let empty = ListeningHistory(policy: .all(timeZone: .gmt))
    let ranking = empty.rankingOverTime(by: .artist, limit: 5)
    #expect(ranking.items.isEmpty && ranking.periods.isEmpty && ranking.partialPeriod == nil)
  }

  @Test func theMonthsOfAYearAreRankedAmongTheItemsOfEachMonth() throws {
    // January: Alpha 2, Beta 1. February: Beta 3. March: Alpha 1, Gamma 1, Delta 1.
    let history = try history(
      [
        ("2024-01-02T10:00:00Z", 0, 1), ("2024-01-03T10:00:00Z", 0, 1),
        ("2024-01-04T10:00:00Z", 2, 1), ("2024-02-02T10:00:00Z", 2, 1),
        ("2024-02-03T10:00:00Z", 2, 1), ("2024-02-04T10:00:00Z", 2, 1),
        ("2024-03-02T10:00:00Z", 0, 1), ("2024-03-03T10:00:00Z", 3, 1),
        ("2024-03-04T10:00:00Z", 4, 1), ("2023-05-01T10:00:00Z", 3, 5),
      ].sorted { $0.0 < $1.0 })
    let ranking = history.rankingOverTime(by: .artist, limit: 2, scope: .months(year: 2024))
    // The most played of 2024 are Alpha and Beta, with 3 and 4 plays. 2023 is not counted.
    #expect(ranking.items.map(\.title) == ["Beta", "Alpha"])
    #expect(ranking.periods.map(\.month) == (1...12).map { $0 })
    #expect(ranking.periods.allSatisfy { $0.year == 2024 })
    let beta = ranking.items[0].ranks
    let alpha = ranking.items[1].ranks
    #expect(alpha.prefix(3).map(\.rank) == [1, nil, 1])
    #expect(beta.prefix(3).map(\.rank) == [2, 1, nil])
    // In March the three have one play each, so the title orders them: Alpha, Delta, Gamma.
    #expect(alpha[2].plays == 1)
    #expect(alpha[3...].allSatisfy { $0.rank == nil && $0.plays == 0 })
  }

  @Test func aMonthStartsAtMidnightInTheZoneOfThePolicy() throws {
    // 23:30 UTC on January 31 is February in Tokyo.
    let rows = [("2024-01-31T23:30:00Z", 0, 1), ("2024-02-10T10:00:00Z", 0, 1)]
    let utc = try history(rows).rankingOverTime(by: .artist, limit: 1, scope: .months(year: 2024))
    #expect(utc.items[0].ranks.prefix(2).map(\.plays) == [1, 1])
    let tokyo = try history(rows, in: Self.tokyo)
      .rankingOverTime(by: .artist, limit: 1, scope: .months(year: 2024))
    #expect(tokyo.items[0].ranks.prefix(2).map(\.plays) == [0, 2])
  }

  @Test func theShareOfPlaysWithNoTimeIsOfTheMonth() throws {
    // January has 1 dated play and 3 more with no time. February has 1.
    let history = try history([("2024-01-05T10:00:00Z", 0, 4), ("2024-02-05T10:00:00Z", 0, 1)])
    let ranking = history.rankingOverTime(by: .artist, limit: 1, scope: .months(year: 2024))
    #expect(abs(ranking.periods[0].undatedShare - 0.75) < 1e-9)
    #expect(ranking.periods[1].undatedShare == 0)
    #expect(ranking.periods[2].undatedShare == 0)
  }

  @Test func theMonthThatIsNotOverIsPartial() throws {
    let history = try history(rows(plays(2026, 0, 1)))
    let during = try #require("2026-03-10T00:00:00Z".iso8601Date)
    let after = try #require("2027-01-10T00:00:00Z".iso8601Date)
    let ranking = history.rankingOverTime(
      by: .artist, limit: 1, scope: .months(year: 2026), now: during)
    #expect(ranking.partialPeriod?.month == 3)
    #expect(
      history.rankingOverTime(by: .artist, limit: 1, scope: .months(year: 2026), now: after)
        .partialPeriod == nil)
  }

  @Test func aYearWithNoPlaysHasNoMonths() throws {
    let history = try history(rows(plays(2020, 0, 1)))
    let ranking = history.rankingOverTime(by: .artist, limit: 3, scope: .months(year: 2019))
    #expect(ranking.items.isEmpty && ranking.periods.isEmpty)
  }
}

//
//  ListeningMonthChancesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The chance of a play in a month (RFC 0008, "Next month").
struct ListeningMonthChancesTests {
  private func monthStart(_ offset: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: 2020, month: 1 + offset)) ?? .distantPast
  }

  /// A history with a snapshot on the first of each month, and a dated play on the 10th of month
  /// `m` of each album `a` for which `plays(m, a)` is true, an album and an artist to each song.
  /// Snapshots are left out of the months in `gaps`.
  private func history(
    months: Int, albums: Int, gaps: Set<Int> = [], plays: (Int, Int) -> Bool
  ) -> ListeningHistory {
    let snapshots = (0...months).filter { !gaps.contains($0) }.map { monthStart($0) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: (0..<albums).map {
        ListeningHistory.Song(id: "\($0)", name: "S\($0)", duration: 1000, artist: $0, album: $0)
      },
      albums: (0..<albums).map {
        ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
      }, artists: (0..<albums).map { "X\($0)" }, snapshotDates: snapshots)
    for month in 0..<months {
      let date = monthStart(month).addingTimeInterval(9 * 86_400)
      // The snapshot that found it is the first after it.
      let snapshot = snapshots.firstIndex { $0 > date } ?? snapshots.count - 1
      for album in 0..<albums where plays(month, album) {
        builder.append(date: date, song: album, plays: 1, snapshot: snapshot)
      }
    }
    return builder.finish()
  }

  /// Album 0 is played every month, album 1 every fourth month from the first, and album 2 only in
  /// month 5.
  private func steady(months: Int, gaps: Set<Int> = []) -> ListeningHistory {
    history(months: months, albums: 3, gaps: gaps) { month, album in
      switch album {
      case 0: true
      case 1: month % 4 == 0
      default: month == 5
      }
    }
  }

  @Test func theChancesAreOfTheMonthAfterTheLastWholeMonth() throws {
    let chances = steady(months: 39).monthChances(
      by: .album, now: monthStart(39).addingTimeInterval(10 * 86_400))
    #expect(chances.month == monthStart(39))
    // Album 2 has no play in the year before, so it has no chance.
    #expect(chances.items.map(\.id) == [0, 1])
    #expect(chances.items.map(\.title) == ["A0", "A1"])
    #expect(chances.items.map(\.artist) == ["X0", "X1"])
    // Album 1 is not due until month 40, which the months before have shown.
    #expect(chances.items[0].chance > 0.9 && chances.items[1].chance < 0.1)
    // Album 1 was played in months 28, 32 and 36 of the year before.
    #expect(chances.items.map(\.monthsPlayed) == [12, 3])
    #expect(chances.items.map(\.lastMonth) == [monthStart(38), monthStart(36)])
  }

  @Test func theChancesAreTestedOnTheMonthsBefore() throws {
    let chances = steady(months: 40).monthChances(by: .album, now: monthStart(40))
    let score = try #require(chances.score)
    // Months 12 to 39 have chances, and the first 12 of them only fit the chances.
    #expect(score.months == 16)
    #expect(score.cases == 32)
    #expect(score.bands.reduce(0) { $0 + $1.cases } == score.cases)
    // Album 0 has a share of 1 and is played, and album 1 a share of 3/12 and is played in 4 of
    // the 16 months: (4 · 0.75² + 12 · 0.25²) / 32.
    #expect(abs(score.yearShareBrier - 0.093_75) < 1e-12)
    #expect(score.brier < score.baseRateBrier)
    #expect(score.brier.isFinite && score.lastMonthBrier.isFinite)
  }

  @Test func artistsAreCountedByTheirSongs() {
    let chances = steady(months: 40).monthChances(by: .artist, now: monthStart(40))
    #expect(chances.items.map(\.title) == ["X0", "X1"])
    #expect(chances.items.allSatisfy { $0.artist == nil })
  }

  @Test func aMonthAfterAGapHasNoChances() {
    // No snapshot at the start of month 38, so months 37 and 38 are not measured.
    let chances = steady(months: 40, gaps: [38]).monthChances(by: .album, now: monthStart(40))
    #expect(chances.month == nil)
    #expect(chances.items.isEmpty)
  }

  @Test func tooFewMonthsAreNotTested() {
    let chances = steady(months: 20).monthChances(by: .album, now: monthStart(20))
    #expect(chances.month == monthStart(20))
    #expect(chances.score == nil)
    #expect(!chances.wins)
    #expect(chances.items.map(\.id) == [0, 1])
  }

  @Test func noPlaysHaveNoChances() {
    let chances = history(months: 0, albums: 1) { _, _ in false }.monthChances(by: .album)
    #expect(chances.month == nil && chances.items.isEmpty && chances.score == nil)
  }

  @Test func theScoreWinsOnlyWhenItBeatsEveryGuess() {
    let bands = [MonthChanceBand]()
    let better = MonthChanceScore(
      months: 12, cases: 10, brier: 0.05, baseRateBrier: 0.07, lastMonthBrier: 0.06,
      yearShareBrier: 0.08, bands: bands)
    #expect(better.wins && abs(better.bestGuessBrier - 0.06) < 1e-12)
    #expect(abs(better.skill - 1 / 6) < 1e-12)
    let worse = MonthChanceScore(
      months: 12, cases: 10, brier: 0.065, baseRateBrier: 0.07, lastMonthBrier: 0.06,
      yearShareBrier: 0.08, bands: bands)
    #expect(!worse.wins)
  }
}

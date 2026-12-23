//
//  ListeningDayChanceTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// How likely a day is (RFC 0008, Step 4): the range of the chance, and the days it is worked out
/// from.
struct ListeningDayChanceTests {
  // MARK: The range

  /// The weeks of `days` days, each with a play with the chance `chance`. With `stay`, a day is
  /// like the day before with that probability, so the days come in runs, and the share of days
  /// with a play is still `chance`.
  private func weeks(
    days: Int, chance: Double, stay: Double = 0, random: inout SplitMix64
  ) -> [(days: Int, played: Int)] {
    var weeks = [(days: Int, played: Int)]()
    var playedBefore = random.unit() < chance
    for day in 0..<days {
      let played = random.unit() < stay ? playedBefore : random.unit() < chance
      if day % 7 == 0 { weeks.append((0, 0)) }
      weeks[weeks.count - 1].days += 1
      if played { weeks[weeks.count - 1].played += 1 }
      playedBefore = played
    }
    return weeks
  }

  /// How often the range holds the chance, over many seeded windows.
  private func coverage(
    chance: Double, stay: Double, widen: Bool, level: Double = 0.95, runs: Int = 400
  ) -> Double {
    var random = SplitMix64(state: 1_101)
    var held = 0
    for _ in 0..<runs {
      let weeks = weeks(days: 364, chance: chance, stay: stay, random: &random)
      let range: ClosedRange<Double>
      if widen {
        let estimate = DayChance.estimate(weeks: weeks, level: level)
        range = estimate.lower...estimate.upper
      } else {
        // The range of independent days: all of the days as one week, which cannot vary.
        let all = [
          (days: weeks.reduce(0) { $0 + $1.days }, played: weeks.reduce(0) { $0 + $1.played })
        ]
        let estimate = DayChance.estimate(weeks: all, level: level)
        range = estimate.lower...estimate.upper
      }
      if range.contains(chance) { held += 1 }
    }
    return Double(held) / Double(runs)
  }

  @Test func theRangeOfIndependentDaysHoldsTheChanceAsOftenAsItSays() {
    let held = coverage(chance: 0.2, stay: 0, widen: true)
    #expect((0.92...0.98).contains(held))
  }

  @Test func daysInRunsAreWidenedSoTheRangeStillHoldsTheChance() {
    // A day is like the day before half of the time, so the runs are about two days long.
    let plain = coverage(chance: 0.2, stay: 0.5, widen: false)
    let widened = coverage(chance: 0.2, stay: 0.5, widen: true)
    #expect(plain < 0.9)
    #expect(widened >= 0.9)
  }

  @Test func oneDayInThreeIsNotReadAsExactlyAThird() {
    let estimate = DayChance.estimate(weeks: [(days: 3, played: 1)], level: 0.95)
    #expect(estimate.chance > 0.3 && estimate.chance < 0.4)
    #expect(estimate.lower < 0.1 && estimate.upper > 0.8)
    #expect(estimate.dispersion == 1)
  }

  @Test func weeksThatVaryMoreThanDaysWidenTheRange() {
    let even = DayChance.estimate(weeks: Array(repeating: (7, 2), count: 8), level: 0.95)
    let uneven = DayChance.estimate(
      weeks: Array(repeating: (7, 0), count: 6) + [(7, 7), (7, 7)], level: 0.95)
    #expect(even.dispersion == 1)
    #expect(uneven.dispersion > 1)
    #expect(uneven.upper - uneven.lower > even.upper - even.lower)
  }

  // MARK: The days

  /// Song 0 is by artist 0 on album 0, song 1 by artist 1 on album 1.
  private func history(
    _ rows: [(String, Int, Int)], snapshots: [String], since: String? = nil
  ) throws -> ListeningHistory {
    let songs = (0..<2).map {
      ListeningHistory.Song(id: String($0), name: "S\($0)", duration: 1000, artist: $0, album: $0)
    }
    let albums = (0..<2).map {
      ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
    }
    let policy =
      try since.map { ListeningPolicy(timeZone: .gmt, since: try #require($0.iso8601Date)) }
      ?? .all(timeZone: .gmt)
    var builder = ListeningHistory.Builder(
      policy: policy, songs: songs, albums: albums, artists: ["X", "Y"],
      snapshotDates: snapshots.compactMap(\.iso8601Date))
    // A play is found by the first snapshot on or after it.
    let days = snapshots.compactMap(\.iso8601Date)
    for (date, song, plays) in rows {
      let date = try #require(date.iso8601Date)
      builder.append(
        date: date, song: song, plays: plays,
        snapshot: days.firstIndex { $0 >= date } ?? days.count - 1)
    }
    return builder.finish()
  }

  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// Daily snapshots through March 2022, after one a month before it.
  private var snapshots: [String] {
    ["2021-11-01T12:00:00Z", "2021-12-01T12:00:00Z"]
      + (0..<90).map {
        Date(timeIntervalSince1970: 1_640_995_200 + Double($0) * 86_400).formatted(.iso8601)
      }
  }

  @Test func theDaysStartAfterTheLastLongGapThatHidesPlays() throws {
    // The daily snapshots start on January 1, 2022, after a month's gap in which 2 of the 3 plays
    // have no time, so the days start on January 2, and end at the end of the day of the last
    // snapshot, March 31.
    let history = try history(
      [("2021-12-15T10:00:00Z", 0, 3), ("2022-01-05T10:00:00Z", 0, 1)], snapshots: snapshots)
    let chances = history.dayChances(by: .artist, limit: 5, now: now)
    #expect(chances.window?.start == "2022-01-02T00:00:00Z".iso8601Date)
    #expect(chances.window?.end == "2022-04-01T00:00:00Z".iso8601Date)
    #expect(chances.days == 89)
    // The play in December is before the days, so artist 0 has one day.
    #expect(chances.items.map(\.days) == [1])
  }

  @Test func aLongGapThatHidesFewPlaysKeepsItsDays() throws {
    // Neither month's gap hides a play: the first has none, and in the second each song is played
    // once. So the days start after the first snapshot, on November 2, 2021.
    let rows = [
      ("2021-12-10T10:00:00Z", 0, 1), ("2021-12-15T10:00:00Z", 1, 1),
      ("2022-01-05T10:00:00Z", 0, 1),
    ]
    let chances = try history(rows, snapshots: snapshots).dayChances(
      by: .artist, limit: 5, now: now)
    #expect(chances.window?.start == "2021-11-02T00:00:00Z".iso8601Date)
    #expect(chances.days == 150)
    #expect(chances.items.map(\.days) == [2, 1])
    // One play in four with no time is not more than the share.
    let some = try history(
      [
        ("2021-12-10T10:00:00Z", 0, 2), ("2021-12-15T10:00:00Z", 1, 1),
        ("2021-12-20T10:00:00Z", 1, 1),
      ], snapshots: snapshots
    ).dayChances(by: .artist, limit: 5, now: now)
    #expect(some.window?.start == "2021-11-02T00:00:00Z".iso8601Date)
  }

  @Test func eachItemCountsItsDaysOnceAndTheMostDaysComeFirst() throws {
    let rows = [
      ("2022-01-10T10:00:00Z", 1, 1), ("2022-01-10T11:00:00Z", 1, 1),
      ("2022-01-11T10:00:00Z", 1, 3), ("2022-01-12T10:00:00Z", 0, 1),
    ]
    let chances = try history(rows, snapshots: snapshots).dayChances(
      by: .artist, limit: 5, now: now)
    #expect(chances.items.map(\.title) == ["Y", "X"])
    #expect(chances.items.map(\.days) == [2, 1])
    #expect(chances.items[0].range.contains(chances.items[0].chance))
    // 2 of the 6 plays have no time.
    #expect(abs(chances.undatedShare - 2.0 / 6) < 1e-12)
    #expect(chances.level == 0.95)
    let one = try history(rows, snapshots: snapshots).dayChances(by: .album, limit: 1, now: now)
    #expect(one.items.map(\.title) == ["A1"])
  }

  @Test func theLastDaysCanBeAsked() throws {
    let chances = try history([("2022-03-20T10:00:00Z", 0, 1)], snapshots: snapshots)
      .dayChances(by: .artist, days: 30, limit: 5, now: now)
    #expect(chances.window?.start == "2022-03-02T00:00:00Z".iso8601Date)
    #expect(chances.days == 30)
  }

  @Test func todayIsNotCountedAndTooFewDaysHaveNoChances() throws {
    let today = try #require("2022-01-20T15:00:00Z".iso8601Date)
    let chances = try history(
      [("2021-12-15T10:00:00Z", 1, 3), ("2022-01-10T10:00:00Z", 0, 1)], snapshots: snapshots
    ).dayChances(by: .artist, limit: 5, now: today)
    #expect(chances.window?.end == "2022-01-20T00:00:00Z".iso8601Date)
    #expect(chances.days == 18 && chances.items.isEmpty)
  }

  @Test func theStartOfThePolicyIsTheEarliestDay() throws {
    let chances = try history(
      [("2022-03-20T10:00:00Z", 0, 1)], snapshots: snapshots, since: "2022-02-01T00:00:00Z"
    ).dayChances(by: .artist, limit: 5, now: now)
    #expect(chances.window?.start == "2022-02-01T00:00:00Z".iso8601Date)
  }

  @Test func aHistoryWithNoSnapshotsHasNoDays() throws {
    let chances = try history([], snapshots: []).dayChances(by: .artist, limit: 5, now: now)
    #expect(chances.window == nil && chances.days == 0 && chances.items.isEmpty)
  }
}

//
//  ListeningHistoryLongRunTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryLongRunTests {
  private static let day = 86_400.0
  private static let start = "2015-01-01T00:00:00Z".iso8601Date ?? .now
  private static let now = "2026-12-19T15:00:00Z".iso8601Date ?? .now

  /// A history from 2015 of artists with one song each, played `perDay` times a day in all, each
  /// at its weight times `growth` to the power of the years since 2015. Artist `i` was added on
  /// `added[i]`, and the others on the first day. Artist `i` is not played before `silent[i]`.
  private func history(
    artists: Int, perDay: Int = 20, seed: UInt64 = 1, growth: [Int: Double] = [:],
    added: [Int: Date] = [:], silent: [Int: Date] = [:], weights fixed: [Double]? = nil
  ) -> ListeningHistory {
    var random = SplitMix64(state: seed)
    let weights = fixed ?? (0..<artists).map { _ in 0.2 + 3 * pow(random.unit(), 3) }
    var builder = ListeningHistory.Builder(
      policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2015),
      songs: (0..<artists).map {
        ListeningHistory.Song(
          id: String($0), name: "s\($0)", duration: 1000, artist: $0, album: $0,
          added: added[$0] ?? Self.start)
      },
      albums: (0..<artists).map {
        ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
      },
      artists: (0..<artists).map { "Artist \($0)" }, snapshotDates: [nil])
    let days = Int(Self.now.timeIntervalSince(Self.start) / Self.day)
    for day in 0..<days {
      let years = Double(day) / 365.25
      var cumulative = [Double]()
      var sum = 0.0
      for artist in 0..<artists {
        let date = Self.start.addingTimeInterval(Double(day) * Self.day)
        let playing =
          (added[artist].map { date >= $0 } ?? true) && (silent[artist].map { date >= $0 } ?? true)
        sum += playing ? weights[artist] * pow(growth[artist] ?? 1, years) : 0
        cumulative.append(sum)
      }
      var times = [(Double, Int)]()
      for _ in 0..<perDay {
        let target = random.unit() * sum
        var low = 0
        var high = artists - 1
        while low < high {
          let middle = (low + high) / 2
          if cumulative[middle] < target { low = middle + 1 } else { high = middle }
        }
        let artist = low
        times.append(((Double(day) + random.unit()) * Self.day, artist))
      }
      for (time, artist) in times.sorted(by: { $0.0 < $1.0 }) {
        builder.append(
          date: Self.start.addingTimeInterval(time), song: artist, plays: 1, snapshot: 0)
      }
    }
    return builder.finish()
  }

  @Test func thePeriodsAreTheCompleteYearsOrHalvesFromTheStart() {
    let history = history(artists: 2, perDay: 2)
    let years = history.longRun(by: .artist, alignment: .month(1), now: Self.now)
    #expect(years.periods.count == 11)
    #expect(years.periods.first?.start == Self.start)
    #expect(years.periods.last?.end == "2026-01-01T00:00:00Z".iso8601Date)
    let halves = history.longRun(
      by: .artist, period: .halfYear, alignment: .month(1), now: Self.now)
    #expect(halves.periods.count == 23)
    #expect(halves.periods.last?.end == "2026-07-01T00:00:00Z".iso8601Date)
  }

  @Test func thePeriodsCanStartInAnyMonth() {
    let history = history(artists: 2, perDay: 2)
    let years = history.longRun(by: .artist, alignment: .month(7), now: Self.now)
    // July 2015 to July 2026.
    #expect(years.periods.count == 11)
    #expect(years.periods.first?.start == "2015-07-01T00:00:00Z".iso8601Date)
    #expect(years.periods.last?.end == "2026-07-01T00:00:00Z".iso8601Date)
    // Half-years that start in April also start in October.
    let halves = history.longRun(
      by: .artist, period: .halfYear, alignment: .month(4), now: Self.now)
    #expect(halves.periods.first?.start == "2015-04-01T00:00:00Z".iso8601Date)
    #expect(halves.periods.last?.end == "2026-10-01T00:00:00Z".iso8601Date)
    #expect(halves.periods.count == 23)
    // Half-years that start in October are the same.
    let october = history.longRun(
      by: .artist, period: .halfYear, alignment: .month(10), now: Self.now)
    #expect(october.periods == halves.periods)
  }

  @Test func theLatestPeriodsEndWhereTheHistoryEnds() {
    let history = history(artists: 2, perDay: 2)
    let end = "2026-12-19T00:00:00Z".iso8601Date
    let years = history.longRun(by: .artist, now: Self.now)
    #expect(years.alignment == .latest)
    #expect(years.periods.count == 11)
    #expect(years.periods.last?.end == end)
    #expect(years.periods.first?.start == "2015-12-19T00:00:00Z".iso8601Date)
    let halves = history.longRun(by: .artist, period: .halfYear, now: Self.now)
    #expect(halves.periods.count == 23)
    #expect(halves.periods.last?.end == end)
    #expect(halves.periods.first?.start == "2015-06-19T00:00:00Z".iso8601Date)
    // Each period starts where the one before it ends.
    #expect(zip(halves.periods, halves.periods.dropFirst()).allSatisfy { $0.end == $1.start })
  }

  @Test func theLatestEdgesDoNotDriftWhenAShortMonthCutsADay() {
    let history = history(artists: 2, perDay: 2)
    let halves = history.longRun(
      by: .artist, period: .halfYear, ending: "2026-08-31T12:00:00Z".iso8601Date, now: Self.now)
    // February is cut to the 28th, and August is back on the 31st.
    #expect(halves.periods.last?.start == "2026-02-28T00:00:00Z".iso8601Date)
    #expect(halves.periods.dropLast().last?.start == "2025-08-31T00:00:00Z".iso8601Date)
  }

  @Test(arguments: LongRunPeriod.allCases)
  func anArtistPlayedMoreEachYearIsGrowing(period: LongRunPeriod) throws {
    let history = history(artists: 20, growth: [0: 1.5])
    let result = history.longRun(by: .artist, period: period, waitMonths: 0, now: Self.now)
    let first = try #require(result.growing.first)
    #expect(first.id == 0 && first.title == "Artist 0")
    // Its share grows less than its plays, since the others' shares shrink as it grows.
    #expect(
      first.range.lowerBound > 1.15 && first.range.contains(first.perYear),
      "\(first.range) \(first.perYear)")
    // The others' shares shrink as it grows, so none of them grows.
    #expect(result.growing.count == 1)
    // Its share and its line are there for each period, and the line rises as much as it grows.
    #expect(
      first.shares.count == result.periods.count && first.fitted.count == result.periods.count)
    #expect(first.shares.allSatisfy { $0 != nil } && first.fitted.allSatisfy { $0 != nil })
    let years = Double(result.periods.count - 1) * Double(period.months) / 12
    #expect(abs(log(first.change) - log(first.perYear) * years) < 1e-9)
  }

  @Test func anItemIsFollowedFromTheFirstPeriodAfterItsWait() throws {
    let added = "2018-06-15T00:00:00Z".iso8601Date ?? .now
    let history = history(artists: 20, growth: [0: 1.6], added: [0: added])
    // A year after June 2018 is June 2019, so its first year is 2020, and it has 6 years.
    let waited = history.longRun(
      by: .artist, alignment: .month(1), waitMonths: 12, atLeast: 6, now: Self.now)
    let afterAYear = try #require(waited.growing.first { $0.id == 0 })
    #expect(afterAYear.first.start == "2020-01-01T00:00:00Z".iso8601Date)
    #expect(afterAYear.periods == 6)
    #expect(
      history.longRun(by: .artist, alignment: .month(1), waitMonths: 12, atLeast: 7, now: Self.now)
        .tooFewPeriods == 1)
    let none = history.longRun(
      by: .artist, alignment: .month(1), waitMonths: 0, atLeast: 6, now: Self.now)
    let atOnce = try #require(none.growing.first { $0.id == 0 })
    #expect(atOnce.first.start == "2019-01-01T00:00:00Z".iso8601Date && atOnce.periods == 7)
  }

  @Test func anItemWithFewerPeriodsIsNotJudged() {
    let added = "2021-03-01T00:00:00Z".iso8601Date ?? .now
    let history = history(artists: 5, added: [0: added])
    let result = history.longRun(by: .artist, waitMonths: 12, atLeast: 7, now: Self.now)
    #expect(result.tooFewPeriods == 1)
    #expect(!result.growing.contains { $0.id == 0 } && !result.fading.contains { $0.id == 0 })
  }

  @Test func anItemThatCameBackLatelyIsNotJudged() throws {
    // Added in 2015, and played only in the last two half-years, as often as the others.
    let back = "2025-12-19T00:00:00Z".iso8601Date ?? .now
    let comeback = history(artists: 20, silent: [0: back])
    let result = comeback.longRun(by: .artist, period: .halfYear, waitMonths: 0, now: Self.now)
    #expect(result.tooSparse == 1)
    #expect(!result.growing.contains { $0.id == 0 })
    // Played in a quarter of its half-years, it is judged, and it grew.
    let quarter = "2024-01-01T00:00:00Z".iso8601Date ?? .now
    let judged = history(artists: 20, silent: [0: quarter]).longRun(
      by: .artist, period: .halfYear, waitMonths: 0, now: Self.now)
    #expect(judged.tooSparse == 0)
    #expect(try #require(judged.growing.first).id == 0)
  }

  @Test func aShortHistoryIsTooShort() {
    let history = history(artists: 2, perDay: 2)
    let result = history.longRun(
      by: .artist, alignment: .month(1), atLeast: 7, ending: "2020-06-01T00:00:00Z".iso8601Date,
      now: Self.now)
    #expect(result.periods.count == 5 && result.isTooShort)
    #expect(result.growing.isEmpty && result.fading.isEmpty && result.tooFewPeriods == 0)
  }

  // The share of 60 artists called growing or fading when nothing changes, over three seeds. The
  // range is quasi-Poisson with Student's t, so it is near 99% when the plays of each period are
  // independent, and 180 artists call a few by chance. The limit is the 2% past which the report
  // could not say that a range holds the trend 99 times in 100.
  @Test(arguments: LongRunPeriod.allCases, [LongRunAlignment.latest, .month(1), .month(4)])
  func whenNothingChangesFewTrendsAreCalled(period: LongRunPeriod, alignment: LongRunAlignment) {
    var called = 0
    var asked = 0
    for seed: UInt64 in 1...3 {
      let result = history(artists: 60, seed: seed).longRun(
        by: .artist, period: period, alignment: alignment, waitMonths: 0, now: Self.now)
      called += result.growing.count + result.fading.count
      asked += 60
    }
    let share = Double(called) / Double(asked)
    #expect(share < 0.02, "\(period) \(alignment): \(share)")
  }

  @Test(.timeLimit(.minutes(1)))
  func aLargeLibraryIsFast() {
    // Many items over the periods, most with few plays.
    let history = history(artists: 3000, perDay: 60)
    let result = history.longRun(by: .artist, period: .halfYear, now: Self.now)
    #expect(result.periods.count == 23)
  }
}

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
  /// `added[i]`, and the others on the first day.
  private func history(
    artists: Int, perDay: Int = 20, seed: UInt64 = 1, growth: [Int: Double] = [:],
    added: [Int: Date] = [:], weights fixed: [Double]? = nil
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
        let playing = added[artist].map { date >= $0 } ?? true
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
    let years = history.longRun(by: .artist, now: Self.now)
    #expect(years.periods.count == 11)
    #expect(years.periods.first?.start == Self.start)
    #expect(years.periods.last?.end == "2026-01-01T00:00:00Z".iso8601Date)
    let halves = history.longRun(by: .artist, period: .halfYear, now: Self.now)
    #expect(halves.periods.count == 23)
    #expect(halves.periods.last?.end == "2026-07-01T00:00:00Z".iso8601Date)
  }

  @Test(arguments: LongRunPeriod.allCases)
  func anArtistPlayedMoreEachYearIsGrowing(period: LongRunPeriod) throws {
    let history = history(artists: 20, growth: [0: 1.5])
    let result = history.longRun(by: .artist, period: period, waitMonths: 0, now: Self.now)
    let first = try #require(result.growing.first)
    #expect(first.id == 0 && first.title == "Artist 0")
    // Its share grows less than its plays, since the others' shares shrink as it grows.
    #expect(first.range.lowerBound > 1.2 && first.range.contains(first.perYear))
    // The others' shares shrink as it grows, so none of them grows.
    #expect(result.growing.count == 1)
  }

  @Test func anItemIsFollowedFromTheFirstPeriodAfterItsWait() throws {
    let added = "2018-06-15T00:00:00Z".iso8601Date ?? .now
    let history = history(artists: 20, growth: [0: 1.6], added: [0: added])
    // A year after June 2018 is June 2019, so its first year is 2020, and it has 6 years.
    let waited = history.longRun(by: .artist, waitMonths: 12, atLeast: 6, now: Self.now)
    let afterAYear = try #require(waited.growing.first { $0.id == 0 })
    #expect(afterAYear.first.start == "2020-01-01T00:00:00Z".iso8601Date)
    #expect(afterAYear.periods == 6)
    #expect(
      history.longRun(by: .artist, waitMonths: 12, atLeast: 7, now: Self.now).tooFewPeriods == 1)
    let none = history.longRun(by: .artist, waitMonths: 0, atLeast: 6, now: Self.now)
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

  @Test func aShortHistoryIsTooShort() {
    let history = history(artists: 2, perDay: 2)
    let result = history.longRun(
      by: .artist, atLeast: 7, ending: "2020-06-01T00:00:00Z".iso8601Date, now: Self.now)
    #expect(result.periods.count == 5 && result.isTooShort)
    #expect(result.growing.isEmpty && result.fading.isEmpty && result.tooFewPeriods == 0)
  }

  // The share of 60 artists called growing or fading when nothing changes, over three seeds. The
  // range is quasi-Poisson with Student's t, so it is near 99% when the plays of each period are
  // independent, and 180 artists call a few by chance. The limit is the 2% past which the report
  // could not say that a range holds the trend 99 times in 100.
  @Test(arguments: LongRunPeriod.allCases)
  func whenNothingChangesFewTrendsAreCalled(period: LongRunPeriod) {
    var called = 0
    var asked = 0
    for seed: UInt64 in 1...3 {
      let result = history(artists: 60, seed: seed).longRun(
        by: .artist, period: period, waitMonths: 0, now: Self.now)
      called += result.growing.count + result.fading.count
      asked += 60
    }
    let share = Double(called) / Double(asked)
    #expect(share < 0.02, "\(period): \(share)")
  }

  @Test(.timeLimit(.minutes(1)))
  func aLargeLibraryIsFast() {
    // Many items over the periods, most with few plays.
    let history = history(artists: 3000, perDay: 60)
    let result = history.longRun(by: .artist, period: .halfYear, now: Self.now)
    #expect(result.periods.count == 23)
  }
}

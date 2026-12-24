//
//  ListeningHistorySeasonalityTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The seasons of the plays: a classical decomposition by month (RFC 0008, Step 3).
struct ListeningHistorySeasonalityTests {
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  private func monthStart(_ offset: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: 2020, month: 1 + offset)) ?? .now
  }

  /// A snapshot at the start of each month from January 2020 for `months` months and one after,
  /// leaving out `skipped`, and in each month `plays(month of the year)` dated plays.
  private func history(
    months: Int = 48, skipped: Set<Int> = [], plays: (Int) -> Int = { $0 == 12 ? 20 : 10 }
  ) -> ListeningHistory {
    let snapshots = (0...months).filter { !skipped.contains($0) }.map(monthStart)
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: [ListeningHistory.Song(id: "0", name: "s", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots)
    for offset in 0..<months {
      let start = monthStart(offset)
      // The snapshot after the month.
      let snapshot = snapshots.firstIndex { $0 > start } ?? snapshots.count - 1
      for play in 0..<plays(offset % 12 + 1) {
        builder.append(
          date: start.addingTimeInterval(Double(play) * 86_400 + 43_200), song: 0, plays: 1,
          snapshot: snapshot)
      }
    }
    return builder.finish()
  }

  @Test func aBusyMonthIsAboveTheTrend() throws {
    let seasonality = history().seasonality(now: now)
    #expect(seasonality.isComplete)
    // The months with the 13 around them are July 2020 through June 2023.
    #expect(seasonality.measuredMonths == 36)
    #expect(seasonality.first == monthStart(6) && seasonality.last == monthStart(41))
    #expect(seasonality.months.allSatisfy { $0.years == 3 })
    let indices = seasonality.months.compactMap(\.index)
    #expect(abs(indices.reduce(0, +) / 12 - 1) < 1e-9)
    let december = try #require(seasonality.months[11].index)
    #expect(december > 1.5)
    #expect(seasonality.months.dropLast().allSatisfy { ($0.index ?? 1) < 1 })
    #expect(seasonality.busiest?.month == 12)
    // Each year is the same, so the least and the most are the index.
    let low = try #require(seasonality.months[11].low)
    #expect(abs(low - december) < 1e-9)
  }

  @Test func evenPlaysHaveNoSeasons() {
    let seasonality = history(plays: { _ in 10 }).seasonality(now: now)
    #expect(seasonality.months.allSatisfy { abs(($0.index ?? 0) - 1) < 1e-9 })
  }

  @Test func monthsAroundAGapInTheSnapshotsAreNotMeasured() {
    // No snapshot at the start of March or April 2022, so February through April 2022 are in a
    // gap of three months, and the months within six of them are not measured.
    let seasonality = history(skipped: [26, 27]).seasonality(now: now)
    let all = history().seasonality(now: now)
    #expect(seasonality.measuredMonths < all.measuredMonths)
    // The months of 2022 that are not measured are measured in fewer years.
    #expect(seasonality.months.contains { $0.years < 3 })
  }

  @Test func tooFewMonthsHaveNoSeasons() {
    // 24 months measure July 2020 through June 2021, one year of each month.
    let seasonality = history(months: 24).seasonality(now: now)
    #expect(seasonality.measuredMonths == 12)
    #expect(seasonality.months.allSatisfy { $0.index == nil && $0.years == 1 })
    #expect(!seasonality.isComplete && seasonality.busiest == nil)
    #expect(history(months: 12).seasonality(now: now).measuredMonths == 0)
  }

  @Test func theMonthThatIsNotOverIsLeftOut() {
    // Now is in December 2023, so its month and the ones after are not counted, and June 2023
    // is not measured, since December 2023 is one of the 13 months around it.
    let seasonality = history().seasonality(now: monthStart(47).addingTimeInterval(86_400))
    #expect(seasonality.last == monthStart(40))
  }
}

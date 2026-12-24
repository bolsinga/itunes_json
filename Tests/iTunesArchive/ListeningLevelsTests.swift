//
//  ListeningLevelsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The levels of the plays a month (RFC 0008, "Change points"). The expected stretches and noise
/// were worked out by a separate Python program of the same optimal partitioning.
struct ListeningLevelsTests {
  /// A noise that repeats every 12 values.
  private let noise = [0.8, -1.1, 0.3, 1.4, -0.6, -1.3, 0.9, 0.2, -0.4, 1.0, -0.9, 0.5]

  @Test func theNoiseIsTheMedianStepScaledToAStandardDeviation() {
    #expect(abs(LevelSplit.noise(of: [1, 3, 2, 5]) - 2.096_716_165_6) < 1e-9)
    #expect(LevelSplit.noise(of: [4, 4, 4]) == 0)
    #expect(LevelSplit.noise(of: [7]) == 0)
  }

  @Test func aSeriesIsSplitWhereItsLevelChanges() {
    let first: [Double] = (0..<18).map { 10 + noise[$0 % 12] }
    let second: [Double] = (0..<12).map { 16 + noise[($0 + 5) % 12] }
    let third: [Double] = (0..<10).map { 11 + noise[($0 + 3) % 12] }
    let values = first + second + third
    #expect(
      LevelSplit.stretches(of: values, minLength: 6, penalty: 3 * log(40.0)) == [
        0..<18, 18..<30, 30..<40,
      ])
  }

  @Test func aSeriesOfOneLevelIsOneStretch() {
    let values = (0..<40).map { 10 + noise[$0 % 12] }
    #expect(LevelSplit.stretches(of: values, minLength: 6, penalty: 3 * log(40.0)) == [0..<40])
    // Too short to have two stretches, with no noise, or empty.
    #expect(LevelSplit.stretches(of: [1, 9, 1, 9], minLength: 6, penalty: 1) == [0..<4])
    #expect(LevelSplit.stretches(of: [3, 3, 3, 3], minLength: 1, penalty: 1) == [0..<4])
    #expect(LevelSplit.stretches(of: [], minLength: 6, penalty: 1).isEmpty)
  }

  private func monthStart(_ offset: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: 2020, month: 1 + offset)) ?? .distantPast
  }

  /// A history with a snapshot on the first of each month, and `plays[i]` dated plays on the 10th
  /// of month `i`, so every month is measured. Snapshots are left out of the months in `gaps`.
  private func history(_ plays: [Int], gaps: Set<Int> = []) -> ListeningHistory {
    let snapshots = (0...plays.count).filter { !gaps.contains($0) }.map { monthStart($0) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"],
      snapshotDates: snapshots)
    for (month, count) in plays.enumerated() {
      let date = monthStart(month).addingTimeInterval(9 * 86_400)
      // The snapshot that found it is the first after it.
      let snapshot = snapshots.firstIndex { $0 > date } ?? snapshots.count - 1
      for _ in 0..<count {
        builder.append(date: date, song: 0, plays: 1, snapshot: snapshot)
      }
    }
    return builder.finish()
  }

  @Test func thePlaysAMonthFallIntoLevels() {
    let plays =
      (0..<30).map { 100 + Int(noise[$0 % 12] * 10) }
      + (0..<30).map { 400 + Int(noise[$0 % 12] * 20) }
    let levels = history(plays).listeningLevels(now: monthStart(80))
    #expect(levels.months.count == 60 && levels.months.allSatisfy(\.measured))
    #expect(levels.levels.map(\.start) == [monthStart(0), monthStart(30)])
    #expect(levels.levels.map(\.end) == [monthStart(30), monthStart(60)])
    #expect(levels.levels.map(\.months) == [30, 30])
    #expect(levels.levels[0].change == nil)
    let change = levels.levels[1].change ?? 0
    #expect(change > 3.9 && change < 4.1)
    #expect(levels.changes.map(\.start) == [monthStart(30)])
  }

  @Test func onlyALongRunOfMeasuredMonthsIsSplit() {
    // A gap of two months with no snapshot leaves runs of 20 and 37 months. The shorter run has no
    // level, and a level of the longer one does not change from the run before it.
    let plays = (0..<60).map { $0 < 30 ? 100 : 400 }
    let levels = history(plays, gaps: [21, 22]).listeningLevels(now: monthStart(80))
    #expect(levels.months.filter { !$0.measured }.count == 3)
    #expect(levels.levels.count == 2)
    #expect(levels.levels.first?.start == monthStart(23))
    #expect(levels.levels.first?.change == nil)
  }

  @Test func theMonthThatIsNotOverIsLeftOut() {
    let levels = history(Array(repeating: 100, count: 30)).listeningLevels(now: monthStart(29))
    #expect(levels.months.count == 29)
    #expect(ListeningHistory(policy: .all()).listeningLevels().months.isEmpty)
  }
}

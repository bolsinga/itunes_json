//
//  ListeningChangesCalibrationTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// A test that rising and falling (RFC 0008, Step 3) does not call changes that are not there. A
/// seeded history of plays in which no artist's rate changes is made coarse the way snapshots
/// 30 days apart do it, as in `ListeningEstimateBacktestTests`, so the plays that have no time are
/// spread over the gaps. A change that it calls is then false.
struct ListeningChangesCalibrationTests {
  private static let day = 86_400.0
  private static let epoch = "2020-01-01T00:00:00Z".iso8601Date ?? Date(timeIntervalSince1970: 0)
  private static let days = 1461
  private static let artistCount = 60
  private static let songsPerArtist = 5
  private static let playsPerDay = 40
  private static let gap = 30

  /// A history in which each song is played at its own steady rate, except the songs of artist 0,
  /// which are played `boost` times as often from `boostDay` on.
  private func history(seed: UInt64, boost: Double = 1, from boostDay: Int = Int.max)
    -> ListeningHistory
  {
    var random = SplitMix64(state: seed)
    let songCount = Self.artistCount * Self.songsPerArtist
    let weights = (0..<songCount).map { _ in 0.2 + 3 * pow(random.unit(), 3) }
    var events = [(time: Double, song: Int)]()
    for day in 0..<Self.days {
      var cumulative = [Double]()
      var sum = 0.0
      for song in 0..<songCount {
        let boosted = song / Self.songsPerArtist == 0 && day >= boostDay
        sum += weights[song] * (boosted ? boost : 1)
        cumulative.append(sum)
      }
      for _ in 0..<Self.playsPerDay {
        let target = random.unit() * sum
        var low = 0
        var high = cumulative.count - 1
        while low < high {
          let middle = (low + high) / 2
          if cumulative[middle] < target { low = middle + 1 } else { high = middle }
        }
        let second = (random.unit() * Self.day).rounded(.down)
        events.append((Double(day) * Self.day + second, low))
      }
    }
    events.sort { $0.time < $1.time }

    var snapshotDays = Array(stride(from: Self.gap, to: Self.days, by: Self.gap))
    snapshotDays.append(Self.days)
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: (0..<songCount).map {
        ListeningHistory.Song(
          id: String($0), name: "s\($0)", duration: 1000, artist: $0 / Self.songsPerArtist,
          album: $0 / Self.songsPerArtist, added: Self.epoch)
      },
      albums: (0..<Self.artistCount).map {
        ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
      },
      artists: (0..<Self.artistCount).map { "Artist \($0)" },
      snapshotDates: snapshotDays.map { Self.epoch.addingTimeInterval(Double($0) * Self.day) })
    var rows = [(time: Double, song: Int, plays: Int, snapshot: Int)]()
    var next = 0
    for (index, snapshotDay) in snapshotDays.enumerated() {
      let time = (Double(snapshotDay) + 0.5) * Self.day
      var counts = [Int: (plays: Int, last: Double)]()
      while next < events.count, events[next].time <= time {
        counts[events[next].song, default: (0, 0)].plays += 1
        counts[events[next].song]?.last = events[next].time
        next += 1
      }
      for (song, found) in counts { rows.append((found.last, song, found.plays, index)) }
    }
    rows.sort { ($0.time, $0.song) < ($1.time, $1.song) }
    for row in rows {
      builder.append(
        date: Self.epoch.addingTimeInterval(row.time), song: row.song, plays: row.plays,
        snapshot: row.snapshot)
    }
    return builder.finish()
  }

  /// The share of the artists that are called rising or falling, over many days that the windows
  /// end on.
  private func falseShare(
    of history: ListeningHistory, days: Int, against baseline: ChangeBaseline = .daysBefore
  ) -> Double {
    var called = 0
    var asked = 0
    let first = baseline == .yearEarlier ? 366 + days + 30 : 2 * days + 30
    for end in stride(from: first, to: Self.days, by: 37) {
      let result = history.risingAndFalling(
        by: .artist, days: days, against: baseline,
        now: Self.epoch.addingTimeInterval(Double(end) * Self.day))
      #expect(result.prior != nil)
      called += result.rising.count + result.falling.count
      asked += Self.artistCount
    }
    return Double(called) / Double(asked)
  }

  // The share of artists called rising or falling when nothing changes, with snapshots 30 days
  // apart. Each end of the 99% range is a 0.5% chance, so a range that is right calls 1% at most:
  //
  //     window in days     30       90
  //     seed 1             0.000    0.005
  //     seed 3             0.001    0.005
  //     seed 4             0.000    0.004
  //
  // With a 90% range they are 0.012 to 0.026 and 0.064 to 0.082. The artists differ a lot, so the
  // prior is wide and pulls a ratio in little: the range, and not the prior, is what keeps the
  // false calls down. The limit fails a range that is too narrow, or plays smeared across the edge
  // of a window.

  @Test(arguments: [30, 90], ChangeBaseline.allCases)
  func whenNothingChangesFewChangesAreCalled(days: Int, baseline: ChangeBaseline) {
    let share = falseShare(of: history(seed: 1), days: days, against: baseline)
    #expect(share < 0.01, "\(days) days against \(baseline): \(share)")
  }

  @Test func anArtistPlayedThreeTimesAsOftenIsRising() {
    let end = Self.days - 1
    let history = history(seed: 2, boost: 3, from: end - 90)
    let result = history.risingAndFalling(
      by: .artist, days: 90, now: Self.epoch.addingTimeInterval(Double(end) * Self.day))
    // Its share is less than 3 times what it was, since the share of all the plays is what is
    // compared, and its own plays are a part of all of them.
    #expect(result.rising.first?.id == 0)
    #expect(result.rising.first.map { $0.range.lowerBound > 1.2 } == true)
  }
}

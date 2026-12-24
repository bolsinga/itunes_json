//
//  ListeningEstimateBacktestTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// A backtest of the estimate of undated plays (RFC 0008, Step 2). A history of plays that are all
/// known is made from a seeded generator, then made coarse the way snapshots do it: a row for
/// each song and each snapshot, with the number of plays since the snapshot before and the time
/// of the last of them. The estimate of each year is compared with the true plays of the year, and
/// with the plain guess that puts every play at the last one of its row, which is what the archive
/// does without the estimate.
struct ListeningEstimateBacktestTests {
  private static let day = 86_400.0
  private static let epoch = "2018-01-01T00:00:00Z".iso8601Date ?? Date(timeIntervalSince1970: 0)
  private static let years = 6
  private static let days = 2191  // 2018 to 2023, which has one leap year
  private static let songCount = 300
  private static let playsPerDay = 40

  /// How a song is played in the time after it is added.
  private enum Shape {
    /// At the same rate for as long as it has been added.
    case steady
    /// In a burst after it is added, which fades with a half-life of about two months, as a new
    /// song is.
    case burst
  }

  /// Every play, as seconds since the start, and the song.
  private func plays(_ shape: Shape, seed: UInt64) -> (
    events: [(time: Double, song: Int)], added: [Int]
  ) {
    var random = SplitMix64(state: seed)
    // A song is added in the first three years, and some are played more than others.
    let added = (0..<Self.songCount).map { _ in Int(pow(random.unit(), 1.5) * 1095) }
    let weights = (0..<Self.songCount).map { _ in 0.2 + 3 * pow(random.unit(), 3) }
    var events = [(time: Double, song: Int)]()
    events.reserveCapacity(Self.days * Self.playsPerDay)
    for day in 0..<Self.days {
      var cumulative = [Double]()
      var songs = [Int]()
      var sum = 0.0
      for song in 0..<Self.songCount where added[song] <= day {
        let age = Double(day - added[song])
        sum += weights[song] * (shape == .burst ? exp(-age / 90) + 0.02 : 1)
        cumulative.append(sum)
        songs.append(song)
      }
      guard sum > 0 else { continue }
      for _ in 0..<Self.playsPerDay {
        let target = random.unit() * sum
        var low = 0
        var high = cumulative.count - 1
        while low < high {
          let middle = (low + high) / 2
          if cumulative[middle] < target { low = middle + 1 } else { high = middle }
        }
        let second = (random.unit() * Self.day).rounded(.down)
        events.append((Double(day) * Self.day + second, songs[low]))
      }
    }
    events.sort { $0.time < $1.time }
    return (events, added)
  }

  private struct Errors {
    var estimate: Double
    var plain: Double
    var massGap: Double
    /// The same as `estimate` and `plain`, for the months.
    var monthlyEstimate: Double
    var monthlyPlain: Double
  }

  /// The error of the estimate and of the plain guess, each as the distance from the true plays of
  /// the years as a share of all the plays, for snapshots `gap` days apart.
  private func errors(
    _ shape: Shape, gap: Int, seed: UInt64 = 20_261_209, useAdded: Bool = true,
    halfLife: TimeInterval? = ListeningHistory.undatedHalfLife, startSnapshot: Bool = true
  ) throws -> Errors {
    let (events, added) = plays(shape, seed: seed)
    // The snapshots are made in the middle of their days, and the last one is after every play.
    // A snapshot on the first day, before the songs are added, as an archive starts before the
    // years that it is measured on, so a song added in a span is new in it. Without it the first
    // snapshot has none before it, and its spans start at the date added or not at all.
    var snapshotDays = Array(stride(from: startSnapshot ? 0 : gap, to: Self.days, by: gap))
    snapshotDays.append(Self.days)
    let times = snapshotDays.map { (Double($0) + 0.5) * Self.day }

    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: (0..<Self.songCount).map {
        ListeningHistory.Song(
          id: String($0), name: "s\($0)", duration: 1000, artist: 0, album: 0,
          added: useAdded ? Self.epoch.addingTimeInterval(Double(added[$0]) * Self.day) : nil)
      },
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"],
      snapshotDates: snapshotDays.map { Self.epoch.addingTimeInterval(Double($0) * Self.day) })

    // A row for each song and snapshot: the plays since the snapshot before, and the last one.
    var rows = [(time: Double, song: Int, plays: Int, snapshot: Int)]()
    var next = 0
    for (index, time) in times.enumerated() {
      var counts = [Int: (plays: Int, last: Double)]()
      while next < events.count, events[next].time <= time {
        let event = events[next]
        counts[event.song, default: (0, 0)].plays += 1
        counts[event.song]?.last = event.time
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
    var history = builder.finish()
    history.undatedHalfLife = halfLife

    // The true plays of each year, and what the plain guess has.
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = .gmt
    func year(of seconds: Double) -> Int {
      gregorian.component(.year, from: Self.epoch.addingTimeInterval(seconds))
    }
    var truth = [Int: Double]()
    for event in events { truth[year(of: event.time), default: 0] += 1 }
    var plain = [Int: Double]()
    for row in rows { plain[year(of: row.time), default: 0] += Double(row.plays) }
    let estimate = history.estimatedYears()
    var estimated = [Int: Double]()
    for entry in estimate { estimated[entry.year] = entry.totalPlays }

    let all = Set(truth.keys).union(plain.keys).union(estimated.keys)
    let total = Double(events.count)
    func distance(_ values: [Int: Double]) -> Double {
      all.reduce(0.0) { $0 + abs((values[$1] ?? 0) - (truth[$1] ?? 0)) } / total
    }

    // The same by month, as the year and the month number.
    func month(of seconds: Double) -> Int {
      let date = Self.epoch.addingTimeInterval(seconds)
      return gregorian.component(.year, from: date) * 12 + gregorian.component(.month, from: date)
    }
    var monthTruth = [Int: Double]()
    for event in events { monthTruth[month(of: event.time), default: 0] += 1 }
    var monthPlain = [Int: Double]()
    for row in rows { monthPlain[month(of: row.time), default: 0] += Double(row.plays) }
    var monthEstimated = [Int: Double]()
    for year in history.estimatedMonthsByYear() {
      for entry in year.months { monthEstimated[year.year * 12 + entry.month] = entry.totalPlays }
    }
    let allMonths = Set(monthTruth.keys).union(monthPlain.keys).union(monthEstimated.keys)
    func monthDistance(_ values: [Int: Double]) -> Double {
      allMonths.reduce(0.0) { $0 + abs((values[$1] ?? 0) - (monthTruth[$1] ?? 0)) } / total
    }
    return Errors(
      estimate: distance(estimated), plain: distance(plain),
      massGap: abs(estimated.values.reduce(0, +) - total),
      monthlyEstimate: monthDistance(monthEstimated), monthlyPlain: monthDistance(monthPlain))
  }

  @Test(arguments: [Shape.steady, Shape.burst])
  private func theEstimateKeepsEveryPlay(_ shape: Shape) throws {
    for gap in [30, 300, 1460] {
      #expect(try errors(shape, gap: gap).massGap < 1e-6)
    }
  }

  // The errors that these tests were written against, as a share of all the plays: the estimate
  // spread evenly, the estimate with the half-life of three months for a song added in a span
  // (the default), and the plain guess:
  //
  //     gap in days     30                  300                 540                 730                 1460
  //     steady          0.000 0.000 0.015   0.011 0.010 0.230   0.062 0.058 0.665   0.119 0.152 0.952   0.196 0.427 1.333
  //     burst           0.001 0.001 0.015   0.043 0.030 0.232   0.112 0.038 0.662   0.230 0.087 0.952   0.330 0.216 1.333
  //
  // The half-life is a model of a song that is played most just after it is added, which the
  // burst is and the steady rate is not, so it is closer for the burst and further for the
  // steady rate. A real archive was played as the burst is (RFC 0008, Step 2), and that is why the
  // half-life is the default. The steady rate is scored with the even spread, which is its model.
  // Without the date added, and without the snapshot on the first day, the steady estimate at
  // 730 days is 0.334, since the spans of the first snapshot have no start. The limits are loose enough
  // that a change of the seed does not fail them, and tight enough that an estimate that is no
  // better than the plain guess does.

  @Test func withSnapshotsFarApartTheEstimateIsMuchCloserThanPuttingPlaysAtTheLastOne() throws {
    for gap in [300, 540, 730, 1460] {
      let result = try errors(.steady, gap: gap, halfLife: nil)
      #expect(
        result.estimate <= 0.3 * result.plain,
        "gap \(gap): estimate \(result.estimate), plain \(result.plain)")
    }
    #expect(try errors(.steady, gap: 730, halfLife: nil).estimate < 0.2)
    #expect(try errors(.steady, gap: 1460, halfLife: nil).estimate < 0.3)
  }

  @Test func withSnapshotsEachMonthTheEstimateIsNoWorseThanThePlainGuess() throws {
    for shape in [Shape.steady, Shape.burst] {
      let result = try errors(shape, gap: 30)
      #expect(
        result.estimate <= result.plain + 0.005,
        "\(shape): estimate \(result.estimate), plain \(result.plain)")
    }
  }

  @Test func aSongPlayedInABurstIsEstimatedWorseButFarBetterThanThePlainGuess() throws {
    for gap in [300, 540, 730, 1460] {
      let result = try errors(.burst, gap: gap)
      #expect(
        result.estimate < 0.5 * result.plain,
        "gap \(gap): estimate \(result.estimate), plain \(result.plain)")
    }
    #expect(try errors(.burst, gap: 730).estimate < 0.15)
  }

  @Test func aSongPlayedInABurstIsCloserWithTheHalfLifeThanSpreadEvenly() throws {
    for gap in [300, 540, 730, 1460] {
      let half = try errors(.burst, gap: gap)
      let even = try errors(.burst, gap: gap, halfLife: nil)
      #expect(
        half.estimate < even.estimate && half.monthlyEstimate < even.monthlyEstimate,
        "gap \(gap): half-life \(half.estimate), even \(even.estimate)")
    }
  }

  @Test func withoutTheDateAddedTheEstimateIsMuchWorse() throws {
    let with = try errors(.steady, gap: 730, halfLife: nil, startSnapshot: false)
    let without = try errors(
      .steady, gap: 730, useAdded: false, halfLife: nil, startSnapshot: false)
    #expect(2 * with.estimate < without.estimate)
  }

  // The errors by month, as a share of all the plays (spread evenly, with the half-life, then the
  // plain guess). A month has less to go on than a year, so the estimate is further from the truth
  // than by year:
  //
  //     gap in days     30                  300                 540                 730                 1460
  //     steady          0.005 0.005 0.046   0.065 0.039 1.602   0.102 0.089 1.745   0.123 0.162 1.792   0.204 0.429 1.870
  //     burst           0.008 0.008 0.048   0.166 0.094 1.561   0.222 0.066 1.686   0.242 0.127 1.731   0.330 0.231 1.870
  //
  // The limits say that the estimate by month beats the plain guess by a wide margin.

  @Test func theMonthsOfTheEstimateAreCloserThanPuttingPlaysAtTheLastOne() throws {
    for shape in [Shape.steady, Shape.burst] {
      for gap in [300, 730, 1460] {
        let result = try errors(shape, gap: gap)
        #expect(
          result.monthlyEstimate < 0.6 * result.monthlyPlain,
          "\(shape) gap \(gap): estimate \(result.monthlyEstimate), plain \(result.monthlyPlain)")
      }
    }
  }

  @Test func withSnapshotsEachMonthTheMonthsOfTheEstimateAreNoWorseThanThePlainGuess() throws {
    for shape in [Shape.steady, Shape.burst] {
      let result = try errors(shape, gap: 30)
      #expect(
        result.monthlyEstimate <= result.monthlyPlain + 0.005,
        "\(shape): estimate \(result.monthlyEstimate), plain \(result.monthlyPlain)")
    }
  }
}

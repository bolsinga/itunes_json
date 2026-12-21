//
//  ListeningFadingTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// How fast an album fades (RFC 0008, Step 5): the fit of one album, the albums fitted together,
/// and the months they are fitted from.
struct ListeningFadingTests {
  // MARK: The fit

  /// A Poisson draw with the mean `mean`, by counting the arrivals of exponential gaps.
  private func poisson(_ mean: Double, _ random: inout SplitMix64) -> Double {
    guard mean > 0 else { return 0 }
    if mean > 50 {
      // A normal is close enough for a large mean.
      let u = max(random.unit(), 1e-12)
      let v = random.unit()
      let z = (-2 * log(u)).squareRoot() * cos(2 * Double.pi * v)
      return max(0, (mean + z * mean.squareRoot()).rounded())
    }
    var count = 0.0
    var time = -log(max(random.unit(), 1e-12))
    while time < mean {
      count += 1
      time -= log(max(random.unit(), 1e-12))
    }
    return count
  }

  /// The months of an album with a half-life, from the month it was added. A month's mean is
  /// multiplied by a gamma of shape `shape` and mean 1, so the months vary more than Poisson.
  private func months(
    halfLife: Double, count: Int, start: Double = 0.02, floor: Double = 0.002,
    exposure: Double = 600, shape: Int = 2, random: inout SplitMix64
  ) -> FadeFit.Months {
    var months = FadeFit.Months(plays: [], exposure: [], ages: [])
    for month in 0..<count {
      let age = Double(month) + 0.5
      let mean = exposure * (start * exp(-M_LN2 * age / halfLife) + floor)
      let gamma = (0..<shape).reduce(0) { total, _ in total - log(max(random.unit(), 1e-12)) }
      months.plays.append(poisson(mean * gamma / Double(shape), &random))
      months.exposure.append(exposure)
      months.ages.append(age)
    }
    return months
  }

  @Test func oneAlbumWithManyPlaysFitsItsHalfLife() throws {
    var random = SplitMix64(state: 5)
    let album = months(halfLife: 4, count: 36, exposure: 20_000, shape: 50, random: &random)
    let profile = FadeFit.profile(of: album)
    let best = FadeFit.halfLives[profile.best]
    #expect(best > 3 && best < 5.5)
    let curve = profile.curves[profile.best]
    #expect(abs(curve.start / 0.02 - 1) < 0.15 && abs(curve.floor / 0.002 - 1) < 0.15)
  }

  @Test func theBestCurveCanHaveNoFloorOrNoFade() {
    let ages = (0..<12).map { Double($0) + 0.5 }
    let steady = FadeFit.Months(
      plays: Array(repeating: 5, count: 12), exposure: Array(repeating: 100, count: 12),
      ages: ages)
    let flat = FadeFit.fit(steady, decay: ages.map { exp(-M_LN2 * $0 / 2) })
    #expect(abs(flat.floor - 0.05) < 1e-6 && flat.start < 1e-6)
    let gone = FadeFit.Months(
      plays: [20, 10, 5, 2, 1, 0, 0, 0, 0, 0, 0, 0], exposure: Array(repeating: 100, count: 12),
      ages: ages)
    let fade = FadeFit.fit(gone, decay: ages.map { exp(-M_LN2 * $0 / 1) })
    #expect(fade.floor < 1e-3 && fade.start > 0.2)
  }

  /// How often the ranges of the albums of libraries hold their half-lives, each from 1 to 16
  /// months, fitted together, with the months varying as a gamma of `shape` says.
  private func calibration(shape: Int, seed: UInt64) -> (missed: Double, typical: [Double]) {
    var random = SplitMix64(state: seed)
    var missed = 0
    var count = 0
    var typical = [Double]()
    for _ in 0..<3 {
      var halfLives = [Double]()
      var albums = [FadeFit.Months]()
      for _ in 0..<60 {
        let halfLife = pow(2, 4 * random.unit())
        halfLives.append(halfLife)
        albums.append(months(halfLife: halfLife, count: 30, shape: shape, random: &random))
      }
      let fits = FadeFit.fitTogether(albums, level: 0.95)
      typical.append(fits.typical)
      count += albums.count
      missed += zip(fits.results, halfLives).count { !$0.range.contains($1) }
    }
    return (Double(missed) / Double(count), typical)
  }

  @Test func theRangesHoldTheHalfLivesAsOftenAsTheySay() {
    for shape in [2, 1000] {
      let result = calibration(shape: shape, seed: 7)
      #expect(result.missed <= 0.07)
      // A typical half-life is in the middle of 1 to 16 months.
      #expect(result.typical.allSatisfy { $0 > 2.5 && $0 < 6.5 })
    }
  }

  @Test func monthsThatVaryMoreHaveASmallerK() {
    var random = SplitMix64(state: 11)
    let noisy = (0..<40).map { _ in months(halfLife: 4, count: 30, shape: 2, random: &random) }
    let steady = (0..<40).map { _ in months(halfLife: 4, count: 30, shape: 1000, random: &random) }
    #expect(FadeFit.fitTogether(noisy, level: 0.95).shape < 6)
    #expect(FadeFit.fitTogether(steady, level: 0.95).shape > 50)
  }

  // MARK: The months

  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// A month after January 2020 in GMT, and a day of it.
  private func date(month: Int, day: Int = 10) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let start = calendar.date(from: DateComponents(year: 2020, month: 1, day: day, hour: 12))
    return calendar.date(byAdding: .month, value: month, to: start ?? .now) ?? .now
  }

  /// Album 0 is played the same each month from before 2020. Albums 1 to 4 are added in 2020 and
  /// fade. Album 5 is added a month before the end, and album 6 is never played. Snapshots are
  /// daily, through July 18, 2022.
  private func history() throws -> ListeningHistory {
    let added = [
      date(month: -12), date(month: 0), date(month: 2), date(month: 4), date(month: 6),
      date(month: 28), date(month: 1),
    ]
    let songs = added.indices.map {
      ListeningHistory.Song(
        id: String($0), name: "S\($0)", duration: 1000, artist: 0, album: $0, added: added[$0])
    }
    let albums = added.indices.map {
      ListeningHistory.Album(name: "A\($0)", owner: 0, compilation: false)
    }
    let start = try #require("2019-12-01T12:00:00Z".iso8601Date)
    let snapshots = (0..<(31 * 31)).map { start.addingTimeInterval(Double($0) * 86_400) }
    var plays = [(Date, Int)]()
    for month in 0..<30 {
      for day in 1...20 { plays.append((date(month: month, day: day), 0)) }
      for album in 1...4 {
        let age = month - [0, 0, 2, 4, 6][album]
        guard age >= 0 else { continue }
        let count = Int((12 * pow(0.5, Double(age) / Double(album + 1))).rounded()) + 1
        for day in 0..<count { plays.append((date(month: month, day: 11 + day % 17), album)) }
      }
      if month >= 28 { plays.append((date(month: month, day: 15), 5)) }
    }
    plays.sort { $0.0 < $1.0 }
    var builder = ListeningHistory.Builder(
      policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2020), songs: songs, albums: albums,
      artists: ["X"], snapshotDates: snapshots)
    for (date, song) in plays {
      let snapshot = min(Int(date.timeIntervalSince(start) / 86_400) + 1, snapshots.count - 1)
      builder.append(date: date, song: song, plays: 1, snapshot: snapshot)
    }
    return builder.finish()
  }

  @Test func theAlbumsAddedDuringTheMonthsAreFitted() throws {
    let fading = try history().albumFading(now: now)
    #expect(fading.window?.start == "2020-01-01T00:00:00Z".iso8601Date)
    #expect(fading.window?.end == "2022-07-01T00:00:00Z".iso8601Date)
    #expect(fading.albums.map(\.title).sorted() == ["A1", "A2", "A3", "A4"])
    #expect(fading.addedBefore == 1 && fading.tooFew == 1)
    let first = try #require(fading.albums.first { $0.title == "A1" })
    #expect(first.months == 30 && first.shares.count == 30 && first.fitted.count == 30)
    #expect(first.range.contains(first.halfLife))
    #expect(first.settles < 1)
    // The most played is first.
    #expect(fading.albums.map(\.plays) == fading.albums.map(\.plays).sorted(by: >))
  }

  @Test func aHistoryWithTooFewMonthsHasNone() throws {
    let fading = try history().albumFading(now: date(month: 3))
    #expect(fading.window == nil && fading.albums.isEmpty)
  }
}

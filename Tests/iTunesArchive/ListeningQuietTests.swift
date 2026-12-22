//
//  ListeningQuietTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// How long albums are played before they go quiet (RFC 0008, Step 5): the Kaplan–Meier estimate,
/// when an album goes quiet, and the curves of a history.
struct ListeningQuietTests {
  // MARK: Kaplan–Meier

  /// Six subjects: events at 1, 1, 2 and 3, and two without one, seen to the end of 2 and 4.
  private let subjects = [(1, true), (1, true), (2, true), (2, false), (3, true), (4, false)].map {
    KaplanMeier.Subject(time: $0, event: $1)
  }

  @Test func theShareIsTheProductOfThoseThatLastEachPeriod() {
    let points = KaplanMeier.curve(subjects, level: 0.95)
    #expect(points.map(\.time) == [0, 1, 2, 3, 4])
    #expect(points.map(\.atRisk) == [6, 6, 4, 2, 1])
    #expect(points.map(\.events) == [0, 2, 1, 1, 0])
    let expected = [1, 4.0 / 6, 0.5, 0.25, 0.25]
    #expect(zip(points.map(\.share), expected).allSatisfy { abs($0 - $1) < 1e-12 })
    #expect(KaplanMeier.median(points, \.share) == 2)
  }

  @Test func theRangeIsGreenwoodsOnTheLogOfMinusTheLog() throws {
    let points = KaplanMeier.curve(subjects, level: 0.95)
    // Worked out in Python: the share to the power exp(±z·√Σ d/(n(n−d)) / |log share|).
    #expect(abs(points[1].lower - 0.194_616_636_8) < 1e-6)
    #expect(abs(points[1].upper - 0.904_434_164_3) < 1e-6)
    #expect(abs(points[2].lower - 0.110_948_260_4) < 1e-6)
    #expect(abs(points[2].upper - 0.803_709_236_9) < 1e-6)
    // No event yet: no range.
    #expect(points[0].lower == 1 && points[0].upper == 1)
  }

  @Test func theCurveStopsWhenTooFewAreSeen() {
    let points = KaplanMeier.curve(subjects, level: 0.95, minimumAtRisk: 4)
    #expect(points.map(\.time) == [0, 1, 2])
    #expect(KaplanMeier.curve([], level: 0.95).isEmpty)
  }

  // MARK: Going quiet

  @Test func anAlbumGoesQuietAfterItsFirstPlay() {
    // Not played in its first two months, played in the third and fifth, then quiet.
    let months: [Double] = [0, 0, 3, 0, 2, 0, 0, 0, 0, 0]
    #expect(
      ListeningHistory.quiet(months, length: 3) == KaplanMeier.Subject(time: 5, event: true))
    // Too few months after to see six quiet ones: followed to the last month a run could start.
    #expect(
      ListeningHistory.quiet(months, length: 6) == KaplanMeier.Subject(time: 4, event: false))
    // An estimate spread thin is not a play.
    #expect(
      ListeningHistory.quiet([2, 0.2, 0.3, 0.1, 0], length: 3)
        == KaplanMeier.Subject(time: 1, event: true))
  }

  // MARK: The history

  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// A month after January 2020 in GMT, and a day of it.
  private func date(month: Int, day: Int = 10) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let start = calendar.date(from: DateComponents(year: 2020, month: 1, day: day, hour: 12))
    return calendar.date(byAdding: .month, value: month, to: start ?? .now) ?? .now
  }

  /// Albums 0 to 11 are added in January 2020, and album i is played in months 0 through i. Album
  /// 12 is played every month. Album 13 was added before and is played, and album 14 is never
  /// played. Snapshots are daily, for 36 months.
  private func history() throws -> ListeningHistory {
    let added =
      (0..<13).map { _ in date(month: 0, day: 1) } + [
        date(month: -12), date(month: 0, day: 1),
      ]
    let songs = added.indices.map {
      ListeningHistory.Song(
        id: String($0), name: "S\($0)", duration: 1000, artist: 0, album: $0, added: added[$0])
    }
    let albums = added.indices.map {
      ListeningHistory.Album(name: "A\($0)", owner: 0, compilation: false)
    }
    let start = try #require("2019-12-01T12:00:00Z".iso8601Date)
    let snapshots = (0..<(37 * 31)).map { start.addingTimeInterval(Double($0) * 86_400) }
    var plays = [(Date, Int)]()
    for month in 0..<36 {
      for album in 0..<12 where month <= album { plays.append((date(month: month), album)) }
      plays.append((date(month: month, day: 12), 12))
      plays.append((date(month: month, day: 14), 13))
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

  @Test func theCurvesFollowTheAlbumsAddedDuringTheMonths() throws {
    let quiet = try history().albumQuiet(now: now)
    #expect(quiet.window?.start == "2020-01-01T00:00:00Z".iso8601Date)
    #expect(quiet.albums == 13 && quiet.addedBefore == 1 && quiet.neverPlayed == 1)
    #expect(quiet.curves.map(\.quietMonths) == ListeningHistory.quietLengths)
    let three = try #require(quiet.curves.first)
    #expect(three.quiet == 12)
    // Album i goes quiet in month i + 1, so 14 − t albums are followed in month t, and the curve
    // stops when fewer than 10 are.
    #expect(three.points.map(\.months) == [0, 1, 2, 3, 4])
    #expect(three.points.map(\.albums) == [13, 13, 12, 11, 10])
    let expected = [13.0, 12, 11, 10, 9].map { $0 / 13 }
    #expect(zip(three.points.map(\.share), expected).allSatisfy { abs($0 - $1) < 1e-12 })
    #expect(three.median == nil)
    #expect(three.share(at: 2)?.range.contains(11.0 / 13) == true)
  }

  @Test func aHistoryWithTooFewMonthsHasNone() throws {
    let quiet = try history().albumQuiet(now: date(month: 6))
    #expect(quiet.window == nil && quiet.curves.isEmpty)
  }
}

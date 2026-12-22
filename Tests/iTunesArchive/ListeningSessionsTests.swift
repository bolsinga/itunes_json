//
//  ListeningSessionsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The two groups of the gaps (RFC 0008, Step 6): the fit, where the groups cross, and how much
/// they overlap.
struct NormalMixtureTests {
  /// A normal value, by the Box–Muller transform.
  private func normal(_ mean: Double, _ deviation: Double, _ random: inout SplitMix64) -> Double {
    let u = max(random.unit(), .leastNormalMagnitude)
    let v = random.unit()
    return mean + deviation * (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
  }

  @Test func equalGroupsCrossHalfwayBetweenTheirMeans() throws {
    let low = NormalMixture.Group(mean: 0, deviation: 1, weight: 0.5)
    let high = NormalMixture.Group(mean: 4, deviation: 1, weight: 0.5)
    let crossing = try #require(NormalMixture.crossing(low, high))
    #expect(abs(crossing - 2) < 1e-12)
  }

  @Test func aHeavierLowGroupPushesTheCrossingUp() throws {
    // 3/4 of the values are in the low group, so the crossing is at 2 + log(3)/4.
    let low = NormalMixture.Group(mean: 0, deviation: 1, weight: 0.75)
    let high = NormalMixture.Group(mean: 4, deviation: 1, weight: 0.25)
    let crossing = try #require(NormalMixture.crossing(low, high))
    #expect(abs(crossing - (2 + log(3) / 4)) < 1e-12)
    #expect(abs(low.density(at: crossing) - high.density(at: crossing)) < 1e-12)
  }

  @Test func groupsOfDifferentWidthsCrossWhereTheirDensitiesAreEqual() throws {
    let low = NormalMixture.Group(mean: 2, deviation: 0.5, weight: 0.8)
    let high = NormalMixture.Group(mean: 9, deviation: 2, weight: 0.2)
    let crossing = try #require(NormalMixture.crossing(low, high))
    #expect(crossing > 2 && crossing < 9)
    #expect(abs(low.density(at: crossing) - high.density(at: crossing)) < 1e-12)
  }

  @Test func theFitFindsTwoGroupsThatAreWellApart() throws {
    var random = SplitMix64(state: 1_103)
    let values =
      (0..<800).map { _ in normal(3, 0.8, &random) }
      + (0..<200).map { _ in normal(10, 1.2, &random) }
    let fit = try #require(NormalMixture.fit(values))
    #expect(abs(fit.low.mean - 3) < 0.15)
    #expect(abs(fit.low.deviation - 0.8) < 0.1)
    #expect(abs(fit.low.weight - 0.8) < 0.03)
    #expect(abs(fit.high.mean - 10) < 0.3)
    #expect(abs(fit.high.deviation - 1.2) < 0.2)
    #expect(fit.crossing > 5 && fit.crossing < 8)
    // The groups are 5 deviations apart, so almost no values are on the wrong side.
    #expect(fit.overlap < 0.01)
  }

  @Test func closeGroupsOverlapMore() throws {
    var random = SplitMix64(state: 1_103)
    let values =
      (0..<500).map { _ in normal(3, 1, &random) } + (0..<500).map { _ in normal(5.5, 1, &random) }
    let fit = try #require(NormalMixture.fit(values))
    #expect(fit.overlap > 0.05)
  }

  @Test func tooFewOrEqualValuesHaveNoFit() {
    #expect(NormalMixture.fit([1, 2, 3]) == nil)
    #expect(NormalMixture.fit(Array(repeating: 4, count: 50)) == nil)
  }

  @Test func theExpectedGapsOfAllTheBinsAddUpToTheGaps() {
    let fit = SessionGapFit(
      insideMean: 3, insideDeviation: 1, insideWeight: 0.75, betweenMean: 10,
      betweenDeviation: 1.5, crossing: 6.5, overlap: 0)
    let wide = fit.expected(from: -100, to: 100, count: 400)
    #expect(abs(wide.inside - 300) < 1e-9 && abs(wide.between - 100) < 1e-9)
    // Half of each group is below its mean.
    let half = fit.expected(from: -100, to: 3, count: 400)
    #expect(abs(half.inside - 150) < 1e-9)
    #expect(abs(fit.limit - exp(6.5)) < 1e-9 && abs(fit.typicalInside - exp(3)) < 1e-9)
  }
}

/// The sessions of the days whose plays have times (RFC 0008, Step 6).
struct ListeningSessionsTests {
  /// Song 0 is by artist X, song 1 by artist Y, and both are 3 minutes long.
  private func history(_ rows: [(Date, Int, Int)], snapshots: [Date]) -> ListeningHistory {
    let songs = (0..<2).map {
      ListeningHistory.Song(
        id: String($0), name: "S\($0)", duration: 180_000, artist: $0, album: $0)
    }
    let albums = (0..<2).map {
      ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
    }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs, albums: albums, artists: ["X", "Y"],
      snapshotDates: snapshots)
    for (date, song, plays) in rows {
      builder.append(date: date, song: song, plays: plays, snapshot: snapshots.count - 1)
    }
    return builder.finish()
  }

  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now
  /// January 1, 2022.
  private let start = Date(timeIntervalSince1970: 1_640_995_200)

  /// Daily snapshots from January 1 through March 31, 2022.
  private var snapshots: [Date] {
    (0..<90).map { start.addingTimeInterval(Double($0) * 86_400) }
  }

  /// Two sessions a day from January 2 for `days` days, at about 10 in the morning and 8 in the
  /// evening, of five songs with gaps of 5 seconds to a minute between them. The morning songs are
  /// X, X, X, Y, Y, and the evening ones Y, Y, Y, X, X.
  private func rows(days: Int, random: inout SplitMix64) -> [(Date, Int, Int)] {
    var rows = [(Date, Int, Int)]()
    for day in 1...days {
      for (hour, songs) in [(10.0, [0, 0, 0, 1, 1]), (20.0, [1, 1, 1, 0, 0])] {
        var time = start.addingTimeInterval(
          Double(day) * 86_400 + hour * 3_600 + random.unit() * 3_600)
        for song in songs {
          rows.append((time, song, 1))
          time.addTimeInterval(180 + exp(log(5) + random.unit() * (log(60) - log(5))))
        }
      }
    }
    return rows
  }

  @Test func theGapsSplitIntoSessionsOfSongsPlayedTogether() throws {
    var random = SplitMix64(state: 1_103)
    let sessions = history(rows(days: 60, random: &random), snapshots: snapshots).sessions(
      now: now)
    let fit = try #require(sessions.fit)
    // 600 plays have 599 gaps: 480 inside the sessions and 119 between them.
    #expect(sessions.gaps == 599)
    #expect(abs(fit.insideWeight - 480.0 / 599) < 0.01)
    #expect(fit.limit > 60 && fit.limit < 8 * 3_600)
    #expect(fit.typicalInside > 5 && fit.typicalInside < 60)
    #expect(fit.overlap < 0.01)
    #expect(sessions.sessions == 120)
    #expect(sessions.daysPlayed == 60)
    #expect(sessions.days == 89)
    #expect(sessions.medianSongs == 5)
    // Five songs of 3 minutes and four gaps of 5 seconds to a minute.
    let median = try #require(sessions.medianLength)
    #expect(median > 15 * 60 && median < 19 * 60)
    #expect(sessions.lengths.map(\.sessions) == [0, 120, 0, 0, 0, 0])
    #expect(sessions.longest.count == ListeningHistory.sessionLongestCount)
    #expect(sessions.longest.allSatisfy { $0.songs == 5 })
    #expect(
      zip(sessions.longest, sessions.longest.dropFirst()).allSatisfy { $0.length >= $1.length })
    #expect(Set(sessions.longest.compactMap(\.artist)).isSubset(of: ["X", "Y"]))
    #expect(sessions.bins.reduce(0) { $0 + $1.count } == 599)
    let expected = sessions.bins.reduce(0) { $0 + $1.inside + $1.between }
    #expect(abs(expected - 599) < 1)
    #expect(sessions.undatedShare == 0)
  }

  @Test func theArtistOfASessionIsTheOneWithTheMostSongs() throws {
    var random = SplitMix64(state: 1_103)
    let sessions = history(rows(days: 60, random: &random), snapshots: snapshots).sessions(
      now: now)
    let morning = try #require(
      sessions.longest.first { Calendar.gmt.component(.hour, from: $0.start) < 12 })
    #expect(morning.artist == "X")
    let evening = try #require(
      sessions.longest.first { Calendar.gmt.component(.hour, from: $0.start) >= 12 })
    #expect(evening.artist == "Y")
  }

  @Test func aGapBeforePlaysWithNoTimeIsNotFitted() throws {
    var random = SplitMix64(state: 1_103)
    var rows = rows(days: 60, random: &random)
    rows[1].2 = 3
    let sessions = history(rows, snapshots: snapshots).sessions(now: now)
    #expect(sessions.gaps == 598)
    // 2 of the 602 plays have no time.
    #expect(abs(sessions.undatedShare - 2.0 / 602) < 1e-12)
  }

  @Test func tooFewGapsHaveNoFit() throws {
    var random = SplitMix64(state: 1_103)
    let sessions = history(rows(days: 5, random: &random), snapshots: snapshots).sessions(
      now: now)
    #expect(sessions.gaps == 49)
    #expect(sessions.fit == nil && sessions.sessions == 0 && sessions.longest.isEmpty)
    #expect(sessions.bins.reduce(0) { $0 + $1.count } == 49)
  }

  @Test func aHistoryWithNoSnapshotsHasNoSessions() {
    let sessions = history([], snapshots: []).sessions(now: now)
    #expect(sessions.window == nil && sessions.gaps == 0 && sessions.fit == nil)
  }
}

extension Calendar {
  fileprivate static var gmt: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }
}

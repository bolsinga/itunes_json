//
//  ListeningHistoryTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt

  private func date(_ text: String) throws -> Date {
    try #require(text.iso8601Date)
  }

  private func builder(_ zone: TimeZone = .gmt) -> ListeningHistory.Builder {
    ListeningHistory.Builder(
      policy: ListeningPolicy(timeZone: zone, since: .distantPast),
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"],
      snapshotDates: [nil, nil])
  }

  // MARK: The policy

  @Test func aYearStartsAtMidnightInTheZone() throws {
    let policy = ListeningPolicy(timeZone: Self.pacific, sinceYear: 2015)
    #expect(policy.since == (try date("2015-01-01T08:00:00Z")))
    #expect(
      ListeningPolicy(timeZone: .gmt, sinceYear: 2015).since == (try date("2015-01-01T00:00:00Z")))
    #expect(ListeningPolicy.all().since == .distantPast)
  }

  @Test func aZoneIsTheSamePolicyHoweverItWasAsked() {
    #expect(
      ListeningPolicy(timeZone: .autoupdatingCurrent, sinceYear: 2000)
        == ListeningPolicy(timeZone: .current, sinceYear: 2000))
  }

  // MARK: The plays

  @Test func aRowHasOneDatedPlayAndTheOthersAreUndated() throws {
    var builder = builder()
    builder.append(date: try date("2026-01-01T10:00:00Z"), song: 0, plays: 1, snapshot: 0)
    builder.append(date: try date("2026-01-20T10:00:00Z"), song: 0, plays: 4, snapshot: 1)
    let history = builder.finish()
    #expect(history.datedPlays == 2)
    #expect(history.undatedPlays == 3)
  }

  @Test func theGapIsTheDaysSinceTheSnapshotBefore() throws {
    var builder = ListeningHistory.Builder(
      policy: ListeningPolicy.all(timeZone: .gmt), songs: [], albums: [], artists: [],
      snapshotDates: [
        try date("2026-01-01T00:00:00Z"), try date("2026-02-01T00:00:00Z"), nil,
        try date("2026-03-01T00:00:00Z"),
      ])
    for snapshot in 0..<4 {
      builder.append(
        date: try date("2026-01-01T10:00:00Z"), song: 0, plays: 1, snapshot: snapshot)
    }
    let history = builder.finish()
    // The first has none before it, and the other two touch the snapshot with no date.
    #expect((0..<4).map { history.gapDays(at: $0) } == [nil, 31, nil, nil])
  }

  @Test func snapshotsOfOneDayAreNoDaysApart() throws {
    let day = try date("2026-02-01T00:00:00Z")
    var builder = ListeningHistory.Builder(
      policy: ListeningPolicy.all(timeZone: .gmt), songs: [], albums: [], artists: [],
      snapshotDates: [try date("2026-01-01T00:00:00Z"), day, day])
    for snapshot in 1..<3 {
      builder.append(date: day, song: 0, plays: 2, snapshot: snapshot)
    }
    let history = builder.finish()
    #expect(history.gapDays(at: 0) == 31)
    #expect(history.gapDays(at: 1) == 0)
  }
}

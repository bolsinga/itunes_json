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

  // MARK: The days

  @Test func aDayIsMidnightToMidnightInTheZone() throws {
    var builder = builder(Self.pacific)
    // 2026-01-15 07:59:59Z is still the 14th in Los Angeles, and 08:00:00Z is the 15th.
    for text in ["2026-01-15T07:59:59Z", "2026-01-15T08:00:00Z", "2026-01-16T07:59:59Z"] {
      builder.append(date: try date(text), song: 0, plays: 1, snapshot: 0)
    }
    let history = builder.finish()
    #expect(history.days[1] == history.days[0] + 1)
    #expect(history.days[2] == history.days[1])
  }

  @Test func theDayNumberCountsDaysSince1970InTheZone() throws {
    var utc = builder()
    utc.append(date: try date("1970-01-01T00:00:00Z"), song: 0, plays: 1, snapshot: 0)
    utc.append(date: try date("2026-12-07T23:59:59Z"), song: 0, plays: 1, snapshot: 0)
    #expect(utc.finish().days == [0, 20_794])
  }

  @Test func daysWithDaylightSavingHaveTheirOwnLength() throws {
    // Los Angeles: 2026-03-08 has 23 hours, and 2026-11-01 has 25.
    var builder = builder(Self.pacific)
    let times = [
      "2026-03-08T08:00:00Z", "2026-03-09T06:59:59Z", "2026-03-09T07:00:00Z",
      "2026-11-01T07:00:00Z", "2026-11-02T07:59:59Z", "2026-11-02T08:00:00Z",
    ]
    for text in times {
      builder.append(date: try date(text), song: 0, plays: 1, snapshot: 0)
    }
    let days = builder.finish().days
    #expect(days[0] == days[1] && days[2] == days[0] + 1)
    #expect(days[3] == days[4] && days[5] == days[3] + 1)
  }

  @Test func rowsOutOfOrderGetTheSameDaysAsRowsInOrder() throws {
    let times = [
      "2026-03-08T08:00:00Z", "2026-01-01T12:00:00Z", "2026-03-08T20:00:00Z",
      "2025-12-31T23:00:00Z", "2026-01-01T12:30:00Z",
    ]
    var forward = builder(Self.pacific)
    for text in times.sorted() {
      forward.append(date: try date(text), song: 0, plays: 1, snapshot: 0)
    }
    var scrambled = builder(Self.pacific)
    for text in times { scrambled.append(date: try date(text), song: 0, plays: 1, snapshot: 0) }
    let byTime = Dictionary(
      uniqueKeysWithValues: zip(forward.finish().dates, forward.finish().days))
    let history = scrambled.finish()
    for (time, day) in zip(history.dates, history.days) { #expect(byTime[time] == day) }
  }

  // MARK: The plays

  @Test func aRowHasOneDatedPlayAndTheOthersAreUndated() throws {
    var builder = builder()
    builder.append(date: try date("2026-01-01T10:00:00Z"), song: 0, plays: 1, snapshot: 0)
    builder.append(date: try date("2026-01-20T10:00:00Z"), song: 0, plays: 4, snapshot: 1)
    builder.skip()
    let history = builder.finish()
    #expect(history.datedPlays == 2)
    #expect(history.undatedPlays == 3)
    #expect(history.skipped == 1)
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
}

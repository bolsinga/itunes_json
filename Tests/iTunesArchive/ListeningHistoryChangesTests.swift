//
//  ListeningHistoryChangesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryChangesTests {
  private static let day = 86_400.0
  private static let now = "2026-12-19T15:00:00Z".iso8601Date ?? .now
  /// The start of the day of `now`, where both windows end.
  private static let today = "2026-12-19T00:00:00Z".iso8601Date ?? .now

  /// A history of artists with one song and one album each, from plays as `(artist, days before
  /// today, plays)`. A row with more than one play has its other plays after the snapshot before.
  private func make(
    artists: Int, plays: [(artist: Int, daysAgo: Double, plays: Int)],
    snapshots: [Double] = []
  ) -> ListeningHistory {
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: (0..<artists).map {
        ListeningHistory.Song(
          id: String($0), name: "s\($0)", duration: 1000, artist: $0, album: $0)
      },
      albums: (0..<artists).map {
        ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
      },
      artists: (0..<artists).map { "Artist \($0)" },
      snapshotDates: snapshots.isEmpty
        ? [nil] : snapshots.map { Self.today.addingTimeInterval(-$0 * Self.day) })
    let rows = plays.sorted { $0.daysAgo > $1.daysAgo }
    for row in rows {
      // The snapshot of a row is the first that is not before it.
      let snapshot = snapshots.isEmpty ? 0 : (snapshots.firstIndex { $0 <= row.daysAgo } ?? 0)
      builder.append(
        date: Self.today.addingTimeInterval(-row.daysAgo * Self.day), song: row.artist,
        plays: row.plays, snapshot: snapshot)
    }
    return builder.finish()
  }

  /// `count` single plays of an artist spread evenly over `days` days that end `end` days ago.
  private func even(_ artist: Int, _ count: Int, over days: Double, endingAgo end: Double = 0)
    -> [(artist: Int, daysAgo: Double, plays: Int)]
  {
    (0..<count).map { (artist, end + days * (Double($0) + 0.5) / Double(count), 1) }
  }

  @Test func theWindowsEndAtTheStartOfToday() {
    let result = make(artists: 1, plays: even(0, 10, over: 60)).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(result.lately.end == Self.today)
    #expect(result.lately.duration == 30 * Self.day)
    #expect(result.before.end == result.lately.start)
    #expect(result.before.duration == 30 * Self.day)
    #expect(result.level == 0.99)
  }

  @Test func anArtistPlayedMuchMoreIsRisingAndTheOthersFall() throws {
    var plays = [(artist: Int, daysAgo: Double, plays: Int)]()
    for artist in 0..<10 { plays += even(artist, 100, over: 60) }
    // Artist 0 has 300 more lately.
    plays += even(0, 300, over: 30)
    let result = make(artists: 10, plays: plays).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(result.prior != nil)
    #expect(result.beforePlays == 500 && result.latelyPlays == 800)
    let rising = try #require(result.rising.first)
    #expect(result.rising.count == 1 && rising.id == 0 && rising.title == "Artist 0")
    #expect(rising.before == 50 && rising.lately == 350)
    #expect(rising.range.lowerBound > 1 && rising.range.contains(rising.ratio))
    // Its share went from 10% to 44%, so the others' shares fell from 10% to 6%, though their plays
    // did not change.
    #expect(result.falling.count + result.unsureFalling == 9)
  }

  @Test func playingEverythingMoreIsNotAChange() {
    var plays = [(artist: Int, daysAgo: Double, plays: Int)]()
    for artist in 0..<10 {
      plays += even(artist, 20 + 10 * artist, over: 30, endingAgo: 30)
      plays += even(artist, 3 * (20 + 10 * artist), over: 30)
    }
    let result = make(artists: 10, plays: plays).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(result.rising.isEmpty && result.falling.isEmpty)
  }

  @Test func aFewPlaysMoreAreNotSure() {
    var plays = [(artist: Int, daysAgo: Double, plays: Int)]()
    for artist in 0..<10 { plays += even(artist, 100, over: 60) }
    plays += even(10, 2, over: 30, endingAgo: 30)
    plays += even(10, 4, over: 30)
    let result = make(artists: 11, plays: plays).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(!result.rising.contains { $0.id == 10 })
    #expect(result.unsureRising >= 1)
  }

  @Test func theUndatedPlaysAreSpreadIntoTheWindows() {
    // A row today with 61 plays, found by a snapshot today, whose snapshot before was 60 days ago:
    // its 60 undated plays are spread over the 60 days, 30 in each window.
    let history = make(
      artists: 1, plays: [(0, 0.25, 61)], snapshots: [60, 0])
    let result = history.risingAndFalling(by: .artist, days: 30, now: Self.now)
    // The snapshot before is at the middle of its day, so the span starts half a day later.
    #expect(abs(result.beforePlays - 60 * 29.5 / 59.25) < 1e-9)
    #expect(abs(result.latelyPlays - (1 + 60 * 29.75 / 59.25)) < 1e-9)
    #expect(abs(result.estimatedShare - 60.0 / 61) < 1e-9)
  }

  @Test func aPlayTodayIsInNeitherWindow() {
    let result = make(artists: 1, plays: [(0, -0.25, 5)]).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(result.beforePlays == 0 && result.latelyPlays == 0)
    #expect(result.prior == nil && result.rising.isEmpty && result.falling.isEmpty)
  }

  @Test func anEmptyHistoryHasNoChanges() {
    let result = ListeningHistory(policy: .all(timeZone: .gmt)).risingAndFalling(
      by: .album, days: 90, now: Self.now)
    #expect(result.prior == nil && result.rising.isEmpty && result.falling.isEmpty)
    #expect(result.unsureRising == 0 && result.unsureFalling == 0)
  }

  @Test func albumsSayTheirArtist() throws {
    var plays = [(artist: Int, daysAgo: Double, plays: Int)]()
    for artist in 0..<10 { plays += even(artist, 100, over: 60) }
    plays += even(3, 300, over: 30)
    let result = make(artists: 10, plays: plays).risingAndFalling(
      by: .album, days: 30, now: Self.now)
    let rising = try #require(result.rising.first)
    #expect(rising.title == "A3" && rising.artist == "Artist 3")
  }

  @Test func theListsAreOrderedByTheEndThatDecides() {
    var plays = [(artist: Int, daysAgo: Double, plays: Int)]()
    for artist in 0..<20 { plays += even(artist, 100, over: 60) }
    plays += even(1, 250, over: 30)
    plays += even(2, 500, over: 30)
    let result = make(artists: 20, plays: plays).risingAndFalling(
      by: .artist, days: 30, now: Self.now)
    #expect(result.rising.map(\.id) == [2, 1])
    let lows = result.rising.map(\.range.lowerBound)
    #expect(lows == lows.sorted(by: >))
    let highs = result.falling.map(\.range.upperBound)
    #expect(highs == highs.sorted())
  }
}

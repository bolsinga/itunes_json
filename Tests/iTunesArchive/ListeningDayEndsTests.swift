//
//  ListeningDayEndsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The artists or albums that start and end a day (RFC 0008, Step 6).
struct ListeningDayEndsTests {
  /// Three songs each of album 0 by X, album 1 by Y and album 2 by Z.
  private var songs: [ListeningHistory.Song] {
    (0..<9).map {
      ListeningHistory.Song(
        id: "\($0)", name: "S\($0)", duration: 200_000, artist: $0 / 3, album: $0 / 3)
    }
  }

  /// January 1, 2022.
  private let start = Date(timeIntervalSince1970: 1_640_995_200)
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// The songs of album `album`.
  private func album(_ album: Int) -> [Int] { (0..<3).map { album * 3 + $0 } }

  /// Each day from January 2 for 60 days, a session at 9:00 and one at `evening(day)` o'clock,
  /// of the songs that `sessions` gives for the day.
  private func history(
    evening: (Int) -> Double = { _ in 20 }, plays: (Int) -> Int = { _ in 1 },
    sessions: (Int) -> (morning: [Int], evening: [Int])
  ) -> ListeningHistory {
    let snapshots = (0..<90).map { start.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs,
      albums: (0..<3).map { ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false) },
      artists: ["X", "Y", "Z"], snapshotDates: snapshots)
    var row = 0
    for day in 1...60 {
      let (morning, night) = sessions(day)
      for (hour, session) in [(9.0, morning), (evening(day), night)] {
        var time = start.addingTimeInterval(Double(day) * 86_400 + hour * 3_600)
        for (index, song) in session.enumerated() {
          builder.append(date: time, song: song, plays: plays(row), snapshot: snapshots.count - 1)
          row += 1
          // Gaps of 3 to 29 seconds inside a session.
          time.addTimeInterval(200 + 3 + Double((day + index) % 27))
        }
      }
    }
    return builder.finish()
  }

  /// Album 0 then album 1 each morning, and in the evening album 2 on even days and album 1 on
  /// odd ones. On January 11 the evening starts at 23:58, so it ends after midnight.
  private func daily(plays: (Int) -> Int = { _ in 1 }) -> ListeningHistory {
    history(
      evening: { $0 == 10 ? 23 + 58.0 / 60 : 20 }, plays: plays,
      sessions: { day in (album(0) + album(1), album(day.isMultiple(of: 2) ? 2 : 1)) })
  }

  @Test func theFirstAndLastAreCountedAgainstChance() throws {
    // Each day starts with A0. Even days play three albums and odd days two, so chance has A0
    // first 30 / 3 + 30 / 2 = 25 times. A2 ends the 30 even days, against 30 / 3 = 10, and A1
    // the 30 odd ones, against 25, since it is played every day.
    let ends = daily().dayEnds(by: .album, now: now)
    #expect(ends.split && ends.daysPlayed == 60)
    #expect(ends.unsureFirsts == 0 && ends.pickedUp == 0)
    let first = ends.items(by: .first, limit: 10)
    #expect(first.map(\.title) == ["A0"])
    #expect(first[0].firsts == 60 && abs(first[0].expectedFirsts - 25) < 1e-9)
    #expect(abs(first[0].lift(.first) - 2.4) < 1e-9)
    #expect(first[0].artist == "X" && first[0].daysPlayed == 60)
    let last = ends.items(by: .last, limit: 10)
    #expect(last.map(\.title) == ["A2", "A1"])
    #expect(last.map(\.lasts) == [30, 30])
    #expect(abs(last[0].expectedLasts - 10) < 1e-9 && abs(last[1].expectedLasts - 25) < 1e-9)
    #expect(ends.items(by: .last, limit: 1).map(\.title) == ["A2"])
  }

  @Test func theTimesAreTheMediansOfTheDays() throws {
    let ends = daily().dayEnds(by: .album, now: now)
    // Every morning starts at 9:00, and most evenings end a little after 20:10.
    #expect(abs((ends.firstStart ?? 0) - 9 * 3_600) < 1e-3)
    let lastEnd = try #require(ends.lastEnd)
    #expect(lastEnd > 20 * 3_600 + 600 && lastEnd < 20 * 3_600 + 720)
  }

  @Test func aSessionPastMidnightEndsTheDayItStarted() {
    // January 11's evening ends after midnight, and January 12 still starts with A0 at 9:00.
    let ends = daily().dayEnds(by: .album, now: now)
    #expect(ends.daysPlayed == 60)
    #expect(ends.items.first { $0.title == "A0" }?.firsts == 60)
  }

  @Test func aDayStartingWithWhatEndedTheDayBeforeIsPickedUp() {
    // Each morning plays album 2 and then album 0, and each evening album 1 and then album 2, so
    // each day after the first starts with the album that ended the day before.
    let ends = history { _ in (album(2) + album(0), album(1) + album(2)) }.dayEnds(
      by: .album, now: now)
    #expect(ends.pickedUp == 59)
    #expect(ends.items.first { $0.title == "A2" }?.firsts == 60)
  }

  @Test func aFirstSongWithPlaysThatHaveNoTimeIsNotKnown() {
    // Row 0 is the first song of January 2.
    let ends = daily { $0 == 0 ? 2 : 1 }.dayEnds(by: .album, now: now)
    #expect(ends.unsureFirsts == 1)
    let first = ends.items.first { $0.title == "A0" }
    #expect(first?.firsts == 59 && first?.lasts == 0)
    // That day is not in what chance expects of the firsts, and is of the lasts.
    #expect(abs((first?.expectedFirsts ?? 0) - (25 - 1.0 / 2)) < 1e-9)
    #expect(ends.undatedShare > 0)
  }

  @Test func artistsAreTheirOwnEnds() {
    let ends = daily().dayEnds(by: .artist, now: now)
    #expect(ends.items(by: .first, limit: 10).map(\.title) == ["X"])
    #expect(ends.items(by: .first, limit: 10).first?.artist == nil)
  }

  @Test func withoutSessionsADayHasNoEnds() {
    let ends = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs, albums: [], artists: [], snapshotDates: []
    ).finish().dayEnds(by: .album, now: now)
    #expect(ends.window == nil && ends.daysPlayed == 0 && !ends.split)
  }
}

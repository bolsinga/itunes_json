//
//  ListeningWhatFollowsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// What artist or album comes right after another (RFC 0008, Step 6).
struct ListeningWhatFollowsTests {
  /// Songs 0 and 1 are by artist X, 2 by Y, 3 by Z, each on an album of its own, song 4 is by X
  /// on album 1, beside song 1, and song 5 is by Y on album 3, beside song 3, as on a compilation.
  private var songs: [ListeningHistory.Song] {
    [(0, 0), (0, 1), (1, 2), (2, 3), (0, 1), (1, 3)].enumerated().map { index, pair in
      ListeningHistory.Song(
        id: "\(index)", name: "S\(index)", duration: 200_000, artist: pair.0, album: pair.1)
    }
  }

  /// January 1, 2022.
  private let start = Date(timeIntervalSince1970: 1_640_995_200)
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// Each day from January 2 for 60 days, two sessions of the songs of `session`.
  private func history(_ session: [Int] = [0, 1, 2, 3, 0, 2], plays: (Int) -> Int = { _ in 1 })
    -> ListeningHistory
  {
    let snapshots = (0..<90).map { start.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs,
      albums: (0..<4).map {
        ListeningHistory.Album(name: "A\($0)", owner: min($0, 2), compilation: false)
      }, artists: ["X", "Y", "Z"], snapshotDates: snapshots)
    var random = SplitMix64(state: 1_103)
    var row = 0
    for day in 1...60 {
      for hour in [10.0, 20.0] {
        var time = start.addingTimeInterval(
          Double(day) * 86_400 + hour * 3_600 + random.unit() * 3_600)
        for song in session {
          builder.append(date: time, song: song, plays: plays(row), snapshot: snapshots.count - 1)
          row += 1
          time.addTimeInterval(200 + 3 + random.unit() * 27)
        }
      }
    }
    return builder.finish()
  }

  @Test func pairsAreCountedAgainstChance() throws {
    // Each session is X X Y Z X Y: once X to X, twice X to Y, once Y to Z and once Z to X, and
    // each of the 119 pauses between the 120 sessions is Y to X. X changes 240 times, Y 239 and
    // Z 120, and 239 of the 599 changes go into X, 240 into Y and 120 into Z. Chance has X to Y
    // 240 × 240 / (599 − 239) = 160 times, Z to X 120 × 239 / (599 − 120) = 59.875, Y to Z
    // 239 × 120 / (599 − 240) = 79.89, and Y to X 239 × 239 / 359 = 159.1, more than its 119.
    let follows = history().whatFollows(by: .artist, now: now)
    #expect(follows.split && follows.subject == .artist)
    #expect(follows.steps == 719 && follows.same == 120 && follows.changes == 599)
    #expect(follows.afterPause == 119)
    #expect(follows.pairs.map(\.fromTitle) == ["X", "Z", "Y"])
    #expect(follows.pairs.map(\.toTitle) == ["Y", "X", "Z"])
    #expect(follows.pairs.map(\.count) == [240, 120, 120])
    let expected = follows.pairs.map(\.expected)
    #expect(
      zip(expected, [160.0, 120.0 * 239 / 479, 239.0 * 120 / 359]).allSatisfy {
        abs($0 - $1) < 1e-9
      })
    #expect(abs(follows.pairs[0].lift - 1.5) < 1e-9)
    #expect(follows.pairs.allSatisfy { $0.fromArtist == nil && $0.toArtist == nil })
  }

  @Test func albumsAreFollowedByTheirOwnPairs() {
    // By album the session is A0 A1 A2 A3 A0 A2, so nothing stays on the same album.
    let follows = history().whatFollows(by: .album, now: now)
    #expect(follows.same == 0 && follows.changes == 719 && follows.afterPause == 119)
    #expect(follows.pairs.contains { $0.fromTitle == "A0" && $0.toTitle == "A1" })
    #expect(follows.pairs.first { $0.fromTitle == "A0" }?.fromArtist == "X")
  }

  @Test func aStepIntoPlaysWithNoTimeIsNotCounted() {
    // Row 2 is the first Y, so the first X to Y is not counted.
    let follows = history { $0 == 2 ? 2 : 1 }.whatFollows(by: .artist, now: now)
    #expect(follows.steps == 718)
    #expect(follows.pairs.first { $0.fromTitle == "X" }?.count == 239)
    #expect(follows.undatedShare > 0)
  }

  @Test func pairsNoMoreThanChanceAreNotListed() {
    // X Y X Y …: every change from X goes to Y and back, which is all that chance allows.
    let follows = history([0, 2, 0, 2, 0, 2]).whatFollows(by: .artist, now: now)
    #expect(follows.changes == 719)
    #expect(follows.pairs.isEmpty)
  }

  @Test func anotherArtistOfTheSameAlbumIsNotAPair() throws {
    // Each session is Z Y X Z Y X, where each Z to Y is inside album 3: 240 steps inside it, and
    // Y to X, X to Z and the 119 pauses, X to Z, are the 479 changes.
    let follows = history([3, 5, 0, 3, 5, 0]).whatFollows(by: .artist, now: now)
    #expect(follows.steps == 719 && follows.same == 0 && follows.withinAlbum == 240)
    #expect(follows.changes == 479)
    #expect(!follows.pairs.contains { $0.fromTitle == "Z" && $0.toTitle == "Y" })
    // By album, Z to Y stays on album 3.
    let albums = history([3, 5, 0, 3, 5, 0]).whatFollows(by: .album, now: now)
    #expect(albums.same == 240 && albums.withinAlbum == 0)
  }

  @Test func withoutSessionsNothingFollows() {
    let follows = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs, albums: [], artists: [], snapshotDates: []
    ).finish().whatFollows(by: .artist, now: now)
    #expect(follows.window == nil && follows.steps == 0 && !follows.split)
  }
}

//
//  ListeningAlbumOrderTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// Which albums are played in order and which are shuffled (RFC 0008, Step 6).
struct ListeningAlbumOrderTests {
  // MARK: The chance of a run in order

  @Test func theChanceOfARunInOrderIsCountedExactly() {
    // Worked out in Python by going through every ordered choice of the songs.
    let cases: [(songs: Int, tracks: Int, chance: Double)] = [
      (3, 3, 1.0 / 6), (3, 5, 8.0 / 60), (3, 10, 28.0 / 720), (4, 8, 28.0 / 1_680),
      (5, 9, 48.0 / 15_120),
    ]
    for (songs, tracks, chance) in cases {
      #expect(abs(ListeningHistory.chanceInOrder(songs: songs, of: tracks) - chance) < 1e-12)
    }
    #expect(ListeningHistory.chanceInOrder(songs: 4, of: 3) == 0)
  }

  // MARK: The runs

  /// Album 0 has 10 tracks on one disc, album 1 two discs of 4, and album 2 no track numbers.
  private var songs: [ListeningHistory.Song] {
    let first = (1...10).map {
      ListeningHistory.Song(
        id: "a\($0)", name: "A\($0)", duration: 200_000, artist: 0, album: 0, disc: 1, track: $0)
    }
    let second = [1, 2].flatMap { disc in
      (1...4).map {
        ListeningHistory.Song(
          id: "b\(disc)-\($0)", name: "B\(disc)-\($0)", duration: 200_000, artist: 1, album: 1,
          disc: disc, track: $0)
      }
    }
    let third = (1...3).map {
      ListeningHistory.Song(id: "c\($0)", name: "C\($0)", duration: 200_000, artist: 2, album: 2)
    }
    return first + second + third
  }

  /// The index of a song of album 0, of album 1, or of album 2.
  private func first(_ track: Int) -> Int { track - 1 }
  private func second(_ disc: Int, _ track: Int) -> Int { 10 + (disc - 1) * 4 + track - 1 }
  private func third(_ song: Int) -> Int { 18 + song - 1 }

  /// January 1, 2022.
  private let start = Date(timeIntervalSince1970: 1_640_995_200)
  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  /// Each day from January 2 for 60 days, a morning session of album 0 from start to end, and an
  /// evening one of album 1 (in order on even days and shuffled on odd ones), album 2, and tracks
  /// 2, 4 and 5 of album 0.
  private func history(plays: (Int) -> Int = { _ in 1 }) -> ListeningHistory {
    let snapshots = (0..<90).map { start.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs,
      albums: [
        ListeningHistory.Album(name: "First", owner: 0, compilation: false, trackCount: 10),
        ListeningHistory.Album(name: "Second", owner: 1, compilation: false, trackCount: 8),
        ListeningHistory.Album(name: "Third", owner: 2, compilation: true, trackCount: 3),
      ], artists: ["X", "Y", "Z"], snapshotDates: snapshots)
    var random = SplitMix64(state: 1_103)
    var row = 0
    for day in 1...60 {
      let inOrder = [second(1, 3), second(1, 4), second(2, 1), second(2, 2)]
      let shuffled = [second(1, 3), second(2, 1), second(1, 1), second(2, 4)]
      let evening =
        (day.isMultiple(of: 2) ? inOrder : shuffled) + [third(1), third(2), third(3)]
        + [first(2), first(4), first(5)]
      for (hour, session) in [(10.0, (1...10).map(first)), (20.0, evening)] {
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

  @Test func runsAreInOrderShuffledOrPlayedThrough() throws {
    let order = history().albumOrder(now: now)
    #expect(order.split)
    #expect(order.songs == 1_200)
    // Album 0 twice a day, album 1 once a day, and album 2 has no track numbers.
    #expect(order.runs == 180 && order.unnumbered == 60)
    #expect(order.inOrder == 150 && order.shuffled == 30 && order.whole == 60)
    #expect(order.inOrderSongs == 900 && order.shuffledSongs == 120)
    #expect(order.chanceInOrder > 0 && order.chanceInOrder < 0.05)
    #expect(order.albums.map(\.title) == ["First", "Second"])
    let first = try #require(order.albums.first)
    #expect(first.runs == 120 && first.inOrder == 120 && first.whole == 60 && first.songs == 780)
    #expect(first.artist == "X" && first.trackCount == 10)
    let second = order.albums[1]
    #expect(second.inOrder == 30 && second.shuffled == 30 && second.inOrderShare == 0.5)
  }

  @Test func eachRunPlayedThroughIsKept() throws {
    let order = history().albumOrder(now: now)
    // Album 0 from start to end each morning.
    #expect(order.playThroughs.count == order.whole)
    #expect(Set(order.playThroughs.map(\.album)) == [0])
    #expect(order.playThroughs.map(\.start) == order.playThroughs.map(\.start).sorted())
    let first = try #require(order.playThroughs.first)
    #expect(first.title == "First" && first.artist == "X")
  }

  @Test func theAlbumsPlayedThroughTheMostAreRankedByYear() throws {
    let order = history().albumOrder(now: now)
    let all = try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, limit: 10)
    #expect(all.map(\.title) == ["First"])
    #expect(all.first?.plays == 60 && all.first?.rank == 1 && all.first?.artist == "X")
    #expect(try order.mostPlayedThrough(in: .year(2022), timeZone: .gmt, limit: 10) == all)
    #expect(try order.mostPlayedThrough(in: .year(2023), timeZone: .gmt, limit: 10).isEmpty)
    // The songs of this history have no year, so none are of one.
    #expect(
      try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, released: 2022, limit: 10)
        .isEmpty)
  }

  @Test func theAlbumsPlayedThroughCanBeOfAMonthAndOfAYearOfSongs() throws {
    let march = "2026-03-10T00:00:00Z".iso8601Date ?? .now
    let order = AlbumOrder(
      window: DateInterval(start: march, duration: 60 * 86_400), split: true,
      playThroughs: [
        AlbumPlayThrough(album: 0, title: "New", artist: "X", start: march, year: 2026),
        AlbumPlayThrough(album: 1, title: "Old", artist: "Y", start: march, year: 1999),
        AlbumPlayThrough(
          album: 0, title: "New", artist: "X", start: march + 30 * 86_400, year: 2026),
      ])
    let inMarch = try order.mostPlayedThrough(
      in: .month(year: 2026, month: 3), timeZone: .gmt, limit: 10)
    // Once each on the same day, so they share first place, by title.
    #expect(inMarch.map(\.title) == ["New", "Old"] && inMarch.map(\.rank) == [1, 1])
    let new = try order.mostPlayedThrough(
      in: .year(2026), timeZone: .gmt, released: 2026, limit: 10)
    #expect(new.map(\.title) == ["New"] && new.map(\.plays) == [2])
  }

  @Test func aRunIsOfTheYearOfMostOfItsSongs() {
    #expect(ListeningHistory.year(of: [2026, 2026, 2020]) == 2026)
    // A tie is the latest, and an unknown year does not count.
    #expect(ListeningHistory.year(of: [2020, 2026, 0, 0, 0]) == 2026)
    #expect(ListeningHistory.year(of: [0, 0]) == nil)
    #expect(ListeningHistory.year(of: []) == nil)
  }

  @Test func theAlbumsPlayedThroughRankByTimesThenLatestThenTitle() throws {
    let day = 86_400.0
    func run(_ album: Int, _ title: String, _ days: Double) -> AlbumPlayThrough {
      AlbumPlayThrough(
        album: album, title: title, artist: nil, start: start.addingTimeInterval(days * day))
    }
    let order = AlbumOrder(
      window: nil,
      playThroughs: [
        run(0, "B", 1), run(1, "A", 2), run(2, "C", 3), run(0, "B", 4), run(3, "D", 3),
        run(4, "E", 400),
      ])
    let ranked = try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, limit: 4)
    // B twice; then the latest, E; C and D tie on the latest, so by title; then A, which is past
    // the limit but tied with the last place. The four played through once share rank 2.
    #expect(ranked.map(\.title) == ["B", "E", "C", "D", "A"])
    #expect(ranked.map(\.rank) == [1, 2, 2, 2, 2])
    #expect(ranked.map(\.plays) == [2, 1, 1, 1, 1])
    let year = try order.mostPlayedThrough(in: .year(2022), timeZone: .gmt, limit: 10)
    #expect(year.map(\.title) == ["B", "C", "D", "A"])
    #expect(year.map(\.rank) == [1, 2, 2, 2])
  }

  @Test func aListStopsAtTheLimitWhenTheLastPlaceIsNotTied() throws {
    func run(_ album: Int, _ days: Double) -> AlbumPlayThrough {
      AlbumPlayThrough(
        album: album, title: "\(album)", artist: nil, start: start.addingTimeInterval(days * 86_400)
      )
    }
    // Album 0 three times, album 1 twice, albums 2 and 3 once.
    let order = AlbumOrder(
      window: nil,
      playThroughs: [
        run(0, 1), run(0, 2), run(0, 3), run(1, 4), run(1, 5), run(2, 6), run(3, 7),
      ])
    let two = try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, limit: 2)
    #expect(two.map(\.title) == ["0", "1"] && two.map(\.rank) == [1, 2])
    // The third place is tied with the fourth, so both are kept.
    let three = try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, limit: 3)
    #expect(three.map(\.title) == ["0", "1", "3", "2"] && three.map(\.rank) == [1, 2, 3, 3])
    #expect(try order.mostPlayedThrough(in: .allTime, timeZone: .gmt, limit: 0).isEmpty)
  }

  @Test func theListsRankByKind() {
    let order = history().albumOrder(now: now)
    #expect(order.albums(by: .inOrder, limit: 5).map(\.title) == ["First", "Second"])
    #expect(order.albums(by: .shuffled, limit: 5).map(\.title) == ["Second"])
    #expect(order.albums(by: .whole, limit: 5).map(\.title) == ["First"])
    #expect(order.albums(by: .inOrder, limit: 1).map(\.title) == ["First"])
  }

  @Test func aRowWithPlaysThatHaveNoTimeEndsARun() {
    // Row 18 is track 4 of album 0 on the first evening, so it starts a run: track 2 is a run of
    // one, and tracks 4 and 5 a run of two, both too few to count.
    let order = history { $0 == 18 ? 2 : 1 }.albumOrder(now: now)
    #expect(order.runs == 179)
    #expect(order.inOrderSongs == 897)
  }

  /// Each day from January 2 for 60 days, a morning session of tracks 6 to 10 of album 0 and then
  /// tracks 1 to 4 of album 1, and an evening one of tracks 1 to 5 of album 0, so the morning
  /// picks up the album that the evening before stopped. With `breakIn`, a song of album 2 is
  /// played first each morning instead.
  private func pausedHistory(breakIn: Bool = false) -> ListeningHistory {
    let snapshots = (0..<90).map { start.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs,
      albums: [
        ListeningHistory.Album(name: "First", owner: 0, compilation: false, trackCount: 10),
        ListeningHistory.Album(name: "Second", owner: 1, compilation: false, trackCount: 8),
        ListeningHistory.Album(name: "Third", owner: 2, compilation: true, trackCount: 3),
      ], artists: ["X", "Y", "Z"], snapshotDates: snapshots)
    var random = SplitMix64(state: 1_103)
    for day in 1...60 {
      let morning =
        (breakIn ? [third(1)] : []) + (6...10).map(first) + (1...4).map { second(1, $0) }
      for (hour, session) in [(9.0, morning), (20.0, (1...5).map(first))] {
        var time = start.addingTimeInterval(
          Double(day) * 86_400 + hour * 3_600 + random.unit() * 3_600)
        for song in session {
          builder.append(date: time, song: song, plays: 1, snapshot: snapshots.count - 1)
          time.addTimeInterval(200 + 3 + random.unit() * 27)
        }
      }
    }
    return builder.finish()
  }

  @Test func aRunGoesOnWhenTheNextSessionPicksTheAlbumUp() throws {
    let order = pausedHistory().albumOrder(now: now)
    // The first morning's tracks 6 to 10, 59 evenings picked up the next morning, and the last
    // evening, of album 0, and 60 mornings of album 1.
    #expect(order.runs == 121 && order.inOrder == 121)
    #expect(order.resumed == 59 && order.whole == 59)
    let first = try #require(order.albums.first { $0.title == "First" })
    #expect(first.runs == 61 && first.whole == 59 && first.songs == 600)
  }

  @Test func anotherAlbumBetweenSessionsEndsTheRun() {
    let order = pausedHistory(breakIn: true).albumOrder(now: now)
    #expect(order.resumed == 0 && order.whole == 0)
    #expect(order.runs == 180)
  }

  @Test func withoutSessionsThereAreNoRuns() {
    let order = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs, albums: [], artists: [], snapshotDates: []
    ).finish().albumOrder(now: now)
    #expect(order.window == nil && order.runs == 0 && !order.split)
  }

  // MARK: Reading the tracks

  private func columns(_ pairs: KeyValuePairs<String, Database.Value>) -> Database.Row {
    pairs.map { Database.Column(column: $0.key, value: $0.value) }
  }

  @Test func theTracksOfAnAlbumAreThoseOfAllOfItsDiscs() throws {
    func disc(id: Int, number: Int, tracks: Int) -> Database.Row {
      columns([
        "id": .integer(Int64(id)), "name": .string("A"), "artistid": .integer(1),
        "compilation": .integer(0), "disccount": .integer(2), "discnumber": .integer(Int64(number)),
        "trackcount": .integer(Int64(tracks)),
      ])
    }
    // Disc 1 has a second row from when its track count changed.
    let names = try ListeningHistoryNames(
      albumRows: [
        disc(id: 1, number: 1, tracks: 4), disc(id: 2, number: 2, tracks: 5),
        disc(id: 3, number: 1, tracks: 3),
      ], artistRows: [columns(["id": .integer(1), "name": .string("Artist")])])
    #expect(names.albums.count == 1)
    #expect(names.albums.first?.trackCount == 9)
  }
}

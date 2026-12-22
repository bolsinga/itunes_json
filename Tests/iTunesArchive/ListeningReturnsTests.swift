//
//  ListeningReturnsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// Which albums are gone back to (RFC 0008, Step 5): the runs of an album's months, and the kinds
/// of the albums of a history.
struct ListeningReturnsTests {
  // MARK: The runs

  /// The runs of plays out of a library of 1,000 plays each month.
  private func runs(_ plays: [Double], minimum: Double = 5) -> (
    episodes: [Range<Int>], usual: Double
  ) {
    ListeningHistory.episodes(
      plays: plays, library: Array(repeating: 1000, count: plays.count), minimumPlays: minimum)
  }

  @Test func monthsFarAboveTheUsualAreRuns() {
    var plays = [Double](repeating: 1, count: 18)
    plays[2] = 20
    plays[3] = 30
    plays[10] = 20
    let found = runs(plays)
    #expect(found.episodes == [2..<4, 10..<11])
    #expect(abs(found.usual - 0.001) < 1e-12)
  }

  @Test func aShortQuietSpellDoesNotEndARun() {
    var plays = [Double](repeating: 0, count: 18)
    // Two quiet months between: one run.
    plays[2] = 20
    plays[5] = 20
    // Three quiet months between: two runs.
    plays[9] = 20
    #expect(runs(plays).episodes == [2..<6, 9..<10])
  }

  @Test func aRunNeedsAPlayOfEachSong() {
    var plays = [Double](repeating: 0, count: 12)
    plays[4] = 8
    #expect(runs(plays, minimum: 10).episodes.isEmpty)
    #expect(runs(plays, minimum: 5).episodes == [4..<5])
  }

  @Test func steadyPlaysHaveNoRuns() {
    let found = runs([Double](repeating: 20, count: 24))
    #expect(found.episodes.isEmpty)
    #expect(abs(found.usual - 0.02) < 1e-12)
    // Twice the usual is not far above it.
    var plays = [Double](repeating: 20, count: 24)
    plays[6] = 40
    #expect(runs(plays).episodes.isEmpty)
  }

  @Test func theTypicalReturnIsTheMiddleOfTheGaps() {
    let interval = DateInterval(start: .now, duration: 1)
    let album = AlbumReturn(
      id: 0, title: "A", kind: .comesBack, from: .now, months: 40, plays: 100,
      episodes: [0..<2, 10..<11, 30..<32].map {
        AlbumReturn.Episode(months: $0, interval: interval, plays: 10)
      })
    #expect(album.typicalReturn == 15)
    #expect(album.quietSince == 8)
    #expect(AlbumReturn.median([]) == nil)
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

  /// Album 0 is played the same each month. Album 1 is played in months 0 and 1, 12, and 24.
  /// Album 2 is added in month 3 and played in months 3 and 4 only. Album 3 is added 6 months before
  /// the end. Album 4 is played once every third month. Snapshots are daily, for 36 months.
  private func history() throws -> ListeningHistory {
    let added = [
      date(month: -12), date(month: 0, day: 1), date(month: 3, day: 1), date(month: 30, day: 1),
      date(month: 0, day: 1),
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
      for day in 1...10 { plays.append((date(month: month, day: day), 0)) }
      if [0, 1, 12, 24].contains(month) {
        for day in 11...20 { plays.append((date(month: month, day: day), 1)) }
      }
      if [3, 4].contains(month) {
        for day in 11...20 { plays.append((date(month: month, day: day), 2)) }
      }
      if month >= 30 {
        for day in 11...20 { plays.append((date(month: month, day: day), 3)) }
      }
      if month % 3 == 0 { plays.append((date(month: month, day: 25), 4)) }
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

  @Test func theAlbumsAreSortedIntoKinds() throws {
    let returns = try history().albumReturns(now: now)
    #expect(returns.window?.start == "2020-01-01T00:00:00Z".iso8601Date)
    #expect(returns.albums(.stays).map(\.title) == ["A0"])
    let back = try #require(returns.albums(.comesBack).first)
    #expect(back.title == "A1")
    #expect(back.episodes.map(\.months) == [0..<2, 12..<13, 24..<25])
    #expect(back.episodes.first?.plays == 20)
    #expect(back.episodes.last?.interval.start == "2022-01-01T00:00:00Z".iso8601Date)
    #expect(returns.typicalReturn == 12)
    let peaked = try #require(returns.albums(.peakedOnce).first)
    #expect(peaked.title == "A2")
    #expect(peaked.from == "2020-04-01T00:00:00Z".iso8601Date)
    #expect(peaked.episodes.map(\.months) == [0..<2])
    #expect(peaked.quietSince == peaked.months - 2)
    #expect(returns.others == 1 && returns.tooFew == 1)
  }

  @Test func aHistoryWithTooFewMonthsHasNone() throws {
    let returns = try history().albumReturns(now: date(month: 6))
    #expect(returns.window == nil && returns.albums.isEmpty)
  }
}

//
//  ListeningHistoryAdditionsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The songs added each year and so far this year (RFC 0008, Step 7).
struct ListeningHistoryAdditionsTests {
  /// Songs 0 and 1 are by artist 0 on album 0, song 2 is by artist 0 on album 1, and song 3 is by
  /// artist 1 on album 2.
  private func history(_ rows: [(String, Int)], timeZone: TimeZone = .gmt) throws
    -> ListeningHistory
  {
    let songs = [(0, 0), (0, 0), (0, 1), (1, 2)].enumerated().map { index, owner in
      ListeningHistory.Song(
        id: String(index), name: "S\(index)", duration: 60_000 * (index + 1), artist: owner.0,
        album: owner.1)
    }
    let albums = [0, 0, 1].map { ListeningHistory.Album(name: "A", owner: $0, compilation: false) }
    var builder = ListeningHistory.Builder(
      additionsIn: timeZone, songs: songs, albums: albums, artists: ["X", "Y"])
    for (date, song) in rows {
      builder.appendAddition(date: try #require(date.iso8601Date), song: song)
    }
    return builder.finish()
  }

  @Test func eachYearCountsItsSongsAndTheAlbumsAndArtistsThatAreNew() throws {
    let years = try history([
      ("2003-05-01T00:00:00Z", 0), ("2003-06-01T00:00:00Z", 1), ("2005-01-01T00:00:00Z", 2),
      ("2005-02-01T00:00:00Z", 3),
    ]).yearsAdded()
    #expect(
      years == [
        YearAdditions(year: 2003, songs: 2, albums: 1, newArtists: 1, duration: 180_000),
        // A year with none is there, with nothing.
        YearAdditions(year: 2004, songs: 0, albums: 0, newArtists: 0, duration: 0),
        // Album 1 is new, though its artist is not.
        YearAdditions(year: 2005, songs: 2, albums: 2, newArtists: 1, duration: 420_000),
      ])
  }

  @Test func theYearIsInTheTimeZoneOfTheHistory() throws {
    // 2004 in UTC, and still 2003 in Los Angeles.
    let rows = [("2004-01-01T05:00:00Z", 0)]
    #expect(try history(rows).yearsAdded().map(\.year) == [2004])
    let pacific = try #require(TimeZone(identifier: "America/Los_Angeles"))
    #expect(try history(rows, timeZone: pacific).yearsAdded().map(\.year) == [2003])
  }

  @Test func anEmptyHistoryHasNoYears() throws {
    let empty = try history([])
    #expect(empty.yearsAdded().isEmpty && empty.addedSoFar() == nil)
  }

  @Test func soFarIsThisYearUntilNowAndTheSameDaysOfLastYear() throws {
    let history = try history([
      ("2024-01-10T00:00:00Z", 0), ("2024-03-01T00:00:00Z", 1), ("2024-03-02T00:00:00Z", 2),
      ("2025-02-01T00:00:00Z", 3),
    ])
    let now = try #require("2025-03-01T12:00:00Z".iso8601Date)
    #expect(
      history.addedSoFar(now: now) == AdditionsSoFar(year: 2025, songs: 1, lastYearSongs: 2))
  }

  @Test func soFarIsNilBeforeTheFirstSong() throws {
    let history = try history([("2024-01-10T00:00:00Z", 0)])
    #expect(history.addedSoFar(now: try #require("2020-01-01T00:00:00Z".iso8601Date)) == nil)
  }
}

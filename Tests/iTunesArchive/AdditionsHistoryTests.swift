//
//  AdditionsHistoryTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The history of the songs added (RFC 0008, Step 7), read from archives that the engine writes.
struct AdditionsHistoryTests {
  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "AdditionsHistoryTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func track(
    id: UInt, name: String, artist: String = "Artist", album: String = "Album",
    trackNumber: Int = 1, added: String
  ) -> Track {
    Track(
      album: album, artist: artist, dateAdded: added, discCount: 1, discNumber: 1, name: name,
      persistentID: id, totalTime: 2000, trackCount: 10, trackNumber: trackNumber, year: 2000)
  }

  private func additions(
    _ snapshots: [(String, [Track])], timeZone: TimeZone = .gmt
  ) async throws -> ListeningHistory {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "archive.db")
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await db.prepareArchive()
    var state = ArchiveState()
    for (tag, tracks) in snapshots {
      try await db.writeArchive(state.apply(iTunesArchive.Tag(tag: tag, item: tracks)))
    }
    await db.close()
    let store = try ArchiveStore(file: url)
    let history = try await store.additionsHistory(timeZone: timeZone)
    await store.close()
    return history
  }

  /// The ID of each row's song and its date, in the order of the rows.
  private func rows(_ history: ListeningHistory) -> [String] {
    zip(history.songIndices, history.dates).map {
      "\(history.songs[$0].id) \($1.formatted(.iso8601))"
    }
  }

  @Test func eachSongIsARowAtItsDateAddedInOrder() async throws {
    let history = try await additions([
      (
        "iTunes-V40-2026-01-01",
        [
          track(id: 3, name: "Three", trackNumber: 3, added: "2010-05-05T10:00:00Z"),
          track(id: 1, name: "One", trackNumber: 1, added: "2004-01-01T00:00:00Z"),
          // Added at the same time as Three, so after it by ID.
          track(id: 4, name: "Four", trackNumber: 4, added: "2010-05-05T10:00:00Z"),
        ]
      )
    ])
    #expect(history.measure == .additions)
    #expect(
      rows(history) == [
        "1 2004-01-01T00:00:00Z", "3 2010-05-05T10:00:00Z", "4 2010-05-05T10:00:00Z",
      ])
    #expect(history.plays == [1, 1, 1] && history.undatedPlays == 0 && history.datedPlays == 3)
    #expect(history.songs.allSatisfy { $0.duration == 2000 })
    #expect(history.policy == .all(timeZone: .gmt))
  }

  @Test func theNamesAreThoseOfTheArchive() async throws {
    let history = try await additions([
      (
        "iTunes-V40-2026-01-01",
        [
          track(
            id: 1, name: "One", artist: "A", album: "First", added: "2004-01-01T00:00:00Z"),
          track(
            id: 2, name: "Two", artist: "B", album: "Second", added: "2005-01-01T00:00:00Z"),
        ]
      )
    ])
    let two = try #require(history.songs.first { $0.name == "Two" })
    #expect(history.artists[two.artist] == "B")
    #expect(history.albums[two.album].name == "Second")
    #expect(two.added == "2005-01-01T00:00:00Z".iso8601Date)
  }

  @Test func aReplacedSongIsCountedOnceAtTheEarliestDateOfItsChain() async throws {
    // Song 20 is replaced by 21, which is replaced by 22: one track, under three IDs.
    let history = try await additions([
      ("iTunes-V40-2026-01-01", [track(id: 20, name: "Moved", added: "2008-03-03T03:03:03Z")]),
      ("iTunes-V40-2026-01-08", [track(id: 21, name: "Moved", added: "2015-01-01T00:00:00Z")]),
      ("iTunes-V40-2026-01-15", [track(id: 22, name: "Moved", added: "2020-01-01T00:00:00Z")]),
    ])
    #expect(rows(history) == ["22 2008-03-03T03:03:03Z"])
    #expect(history.songs.map(\.id) == ["22"])
  }

  @Test func theSurvivorsOwnDateCountsWhenItIsTheEarliest() async throws {
    // The old ID has a later date, which was reset, and the song that replaced it has the first.
    let history = try await additions([
      ("iTunes-V40-2026-01-01", [track(id: 30, name: "Reset", added: "2009-09-09T09:09:09Z")]),
      ("iTunes-V40-2026-01-08", [track(id: 31, name: "Reset", added: "2005-05-05T05:05:05Z")]),
    ])
    #expect(rows(history) == ["31 2005-05-05T05:05:05Z"])
  }

  @Test func aSongThatWasRemovedIsCounted() async throws {
    let history = try await additions([
      (
        "iTunes-V40-2026-01-01",
        [
          track(id: 1, name: "Kept", trackNumber: 1, added: "2004-01-01T00:00:00Z"),
          track(id: 2, name: "Gone", trackNumber: 2, added: "2006-01-01T00:00:00Z"),
        ]
      ),
      (
        "iTunes-V40-2026-01-08",
        [track(id: 1, name: "Kept", trackNumber: 1, added: "2004-01-01T00:00:00Z")]
      ),
    ])
    #expect(rows(history) == ["1 2004-01-01T00:00:00Z", "2 2006-01-01T00:00:00Z"])
    #expect(history.songs.map(\.gone) == [false, true])
    #expect(history.songsGone == 1)
    // Only what is still in the library, which still says how many it left out.
    let kept = history.inLibrary()
    #expect(rows(kept) == ["1 2004-01-01T00:00:00Z"])
    #expect(kept.songsGone == 1 && kept.measure == .additions)
    #expect(kept.yearsAdded().map(\.songs) == [1])
  }

  @Test func anEmptyArchiveHasNoSongs() async throws {
    let history = try await additions([])
    #expect(history.count == 0 && history.songs.isEmpty && history.measure == .additions)
  }

  @Test func aReaderThatHasNoSongsGivesNoHistory() async throws {
    struct Bare: ArchiveReading {
      func counts() async throws -> ArchiveCounts {
        ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0)
      }
      func top(
        _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod,
        released: Int?, limit: Int
      ) async throws -> [RankedItem] { [] }
      func playYears() async throws -> [Int] { [] }
      func playsPerYear() async throws -> [YearPlays] { [] }
    }
    #expect(
      try await Bare().additionsHistory(timeZone: .gmt)
        == ListeningHistory(policy: .all(timeZone: .gmt), measure: .additions))
  }

  // MARK: The rows of the query

  private func columns(_ pairs: KeyValuePairs<String, Database.Value>) -> Database.Row {
    pairs.map { Database.Column(column: $0.key, value: $0.value) }
  }

  /// The four results of the query for one song, with the dates that are given.
  private func results(dates: [String]) -> [[Database.Row]] {
    [
      [
        columns([
          "itunesid": .string("1"), "name": .string("S"), "duration": .integer(1000),
          "artistid": .integer(1), "albumid": .integer(1), "gone": .integer(0),
        ])
      ],
      dates.map { columns(["itunesid": .string("1"), "date": .string($0)]) },
      [
        columns([
          "id": .integer(1), "name": .string("A"), "artistid": .integer(1),
          "compilation": .integer(0), "disccount": .integer(1), "discnumber": .integer(1),
          "trackcount": .integer(3),
        ])
      ],
      [columns(["id": .integer(1), "name": .string("Artist")])],
    ]
  }

  @Test func theEarliestDateIsComparedAsADate() async throws {
    // As text, the second is earlier, since "." sorts before "Z".
    let query = AdditionsHistoryQuery(timeZone: .gmt)
    let history = try await query.history(
      from: results(dates: ["2010-01-01T00:00:00Z", "2010-01-01T00:00:00.500Z"]))
    #expect(history.dates == ["2010-01-01T00:00:00Z".iso8601Date].compactMap { $0 })
  }

  @Test func aSongWithNoDateAddedHasNoRow() async throws {
    let history = try await AdditionsHistoryQuery(timeZone: .gmt).history(from: results(dates: []))
    #expect(history.count == 0 && history.songs.isEmpty)
  }

  @Test func aDateThatIsNotWhatTheArchiveWritesIsAnError() async throws {
    await #expect(throws: DatabaseError.self) {
      try await AdditionsHistoryQuery(timeZone: .gmt).history(from: results(dates: ["yesterday"]))
    }
  }

  @Test func aCancelledReadStops() async throws {
    let query = AdditionsHistoryQuery(timeZone: .gmt)
    let rows = results(dates: ["2010-01-01T00:00:00Z"])
    let task = Task {
      // The task cancels itself, so that it is cancelled before it reads, with no waiting.
      withUnsafeCurrentTask { $0?.cancel() }
      return try await query.history(from: rows)
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  // MARK: The analyses of the plays

  @Test func theAnalysesOfThePlaysCountTheSongsAdded() throws {
    // The same rows as a history of plays, each with one play, and as a history of additions.
    let songs = (0..<3).map {
      ListeningHistory.Song(id: String($0), name: "S\($0)", duration: 1000, artist: $0, album: $0)
    }
    let albums = (0..<3).map {
      ListeningHistory.Album(name: "A\($0)", owner: $0, compilation: false)
    }
    let artists = ["X", "Y", "Z"]
    let rows = [
      ("2004-01-01T10:00:00Z", 0), ("2004-01-01T11:00:00Z", 1), ("2004-03-05T00:00:00Z", 0),
      ("2010-07-04T12:00:00Z", 2),
    ]
    var plays = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt), songs: songs, albums: albums, artists: artists,
      snapshotDates: [nil])
    var added = ListeningHistory.Builder(
      additionsIn: .gmt, songs: songs, albums: albums, artists: artists)
    for (date, song) in rows {
      let date = try #require(date.iso8601Date)
      plays.append(date: date, song: song, plays: 1, snapshot: 0)
      added.appendAddition(date: date, song: song)
    }
    let (played, additions) = (plays.finish(), added.finish())
    #expect(additions.measure == .additions && played.measure == .plays)
    #expect(additions.playsByMonth(in: 2004) == played.playsByMonth(in: 2004))
    #expect(additions.yearCalendar(of: 2004) == played.yearCalendar(of: 2004))
    #expect(
      additions.rankingOverTime(by: .artist, limit: 3)
        == played.rankingOverTime(by: .artist, limit: 3))
    #expect(additions.playsByMonth(in: 2004).months.first?.plays == 2)
  }
}

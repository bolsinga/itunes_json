//
//  ListeningHistoryStoreTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ListeningHistoryStoreTests {
  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "ListeningHistoryStoreTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func track(
    id: UInt, name: String = "Song", album: String = "Album", artist: String = "Artist",
    compilation: Bool? = nil, trackNumber: Int? = nil, trackCount: Int = 3, discCount: Int? = nil,
    discNumber: Int? = nil, playCount: Int? = nil, playDate: String? = nil
  ) -> Track {
    Track(
      album: album, artist: artist, compilation: compilation, dateAdded: "2013-01-01T00:00:00Z",
      discCount: discCount, discNumber: discNumber, name: name, persistentID: id,
      playCount: playCount, playDateUTC: playDate, totalTime: 2000, trackCount: trackCount,
      trackNumber: trackNumber ?? Int(id), year: 2000)
  }

  private func makeArchive(_ snapshots: [(String, [Track])], in directory: URL) async throws
    -> URL
  {
    let url = directory.appending(path: "archive.db")
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await db.prepareArchive()
    var state = ArchiveState()
    for (tag, tracks) in snapshots {
      try await db.writeArchive(state.apply(iTunesArchive.Tag(tag: tag, item: tracks)))
    }
    await db.close()
    return url
  }

  /// Two snapshots a month apart. Song 1 has a play in the first and three more in the second, so
  /// its second row has one dated play and two that are not. A play in 2014 is before the default
  /// start.
  private var snapshots: [(String, [Track])] {
    [
      (
        "iTunes-V40-2026-01-01",
        [
          track(id: 1, name: "One", artist: "A", playCount: 1, playDate: "2026-01-01T10:00:00Z"),
          track(id: 2, name: "Two", artist: "B", playCount: 2, playDate: "2026-01-02T09:00:00Z"),
        ]
      ),
      (
        "iTunes-V40-2026-02-01",
        [
          track(id: 1, name: "One", artist: "A", playCount: 4, playDate: "2026-01-20T10:00:00Z"),
          track(id: 2, name: "Two", artist: "B", playCount: 2, playDate: "2026-01-02T09:00:00Z"),
          track(
            id: 3, name: "Old", artist: "C", compilation: true, playCount: 1,
            playDate: "2014-05-05T05:05:05Z"),
        ]
      ),
    ]
  }

  @Test func theRowsAreTheDatedPlaysInOrderWithTheOthersCounted() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(snapshots, in: directory))

    let history = try await store.listeningHistory(
      policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2015))
    #expect(history.count == 3)
    #expect(
      history.dates.map { $0.formatted(.iso8601) } == [
        "2026-01-01T10:00:00Z", "2026-01-02T09:00:00Z", "2026-01-20T10:00:00Z",
      ])
    #expect(history.plays == [1, 2, 3])
    #expect(history.datedPlays == 3 && history.undatedPlays == 3)
    // The third row was found by the second snapshot, a month after the first.
    #expect(history.gapDays(at: 0) == nil)
    #expect(history.gapDays(at: 2) == 31)
    #expect(history.snapshotDates.count == 2)
    await store.close()
  }

  @Test func songsAlbumsAndArtistsAreNumberedAndNamed() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(snapshots, in: directory))

    let history = try await store.listeningHistory(
      policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2015))
    // Only the songs that have a play since the start.
    #expect(history.songs.map(\.name) == ["One", "Two"])
    let first = history.songs[history.songIndices[0]]
    #expect(first.duration == 2000)
    // The date added is the one that the archive has for the song.
    #expect(first.added == "2013-01-01T00:00:00Z".iso8601Date)
    #expect(history.artists[first.artist] == "A")
    #expect(history.albums[first.album].name == "Album")
    #expect(history.songIndices == [0, 1, 0])
    await store.close()
  }

  @Test func thePolicyChoosesTheStart() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(snapshots, in: directory))

    let all = try await store.listeningHistory(policy: .all(timeZone: .gmt))
    #expect(all.count == 4)
    #expect(all.dates[0].formatted(.iso8601) == "2014-05-05T05:05:05Z")
    let since = try #require("2026-01-02T00:00:00Z".iso8601Date)
    let late = try await store.listeningHistory(
      policy: ListeningPolicy(timeZone: .gmt, since: since))
    #expect(late.count == 2)
    await store.close()
  }

  @Test func aCompilationOwnerIsAnArtistOfTheHistory() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(snapshots, in: directory))

    let history = try await store.listeningHistory(policy: .all(timeZone: .gmt))
    let old = try #require(history.songs.first { $0.name == "Old" })
    #expect(history.albums[old.album].compilation)
    #expect(history.artists[history.albums[old.album].owner] == variousArtistsName)
    #expect(history.artists[old.artist] == "C")
    await store.close()
  }

  @Test func aSongThatASuccessorReplacedHasNoRows() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Song 20 is replaced by song 21, which carries its plays.
    let url = try await makeArchive(
      [
        (
          "iTunes-V40-2026-01-01",
          [
            track(
              id: 20, name: "Moved", artist: "M", trackNumber: 1, playCount: 3,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
        ("iTunes-V40-2026-01-08", [track(id: 21, name: "Moved", artist: "M", trackNumber: 1)]),
        (
          "iTunes-V40-2026-01-15",
          [
            track(
              id: 21, name: "Moved", artist: "M", trackNumber: 1, playCount: 1,
              playDate: "2026-02-20T10:01:02Z")
          ]
        ),
      ], in: directory)
    let store = try ArchiveStore(file: url)

    let history = try await store.listeningHistory(policy: .all(timeZone: .gmt))
    #expect(history.songs.map(\.id) == ["21"])
    // The plays that the archive carried to the successor are a row of their own that is marked,
    // and the plays of the song itself are not.
    #expect(history.carried == [true, false])
    // The counts of the archive have every play once.
    #expect(history.plays.reduce(0, +) == (try await store.counts()).plays)
    await store.close()
  }

  @Test func anEmptyArchiveHasAnEmptyHistory() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive([], in: directory))

    let history = try await store.listeningHistory(
      policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2015))
    #expect(history.count == 0 && history.songs.isEmpty && history.snapshotDates.isEmpty)
    await store.close()
  }

  @Test func aReaderThatHasNoPlaysGivesNoHistory() async throws {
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
    let policy = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
    #expect(try await Bare().listeningHistory(policy: policy) == ListeningHistory(policy: policy))
  }

  @Test func aCancelledReadStops() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(snapshots, in: directory)
    let query = ListeningHistoryQuery(policy: ListeningPolicy(timeZone: .gmt, sinceYear: 2015))
    let database = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let results = try await database.queries(query.statements)
    await database.close()

    let task = Task {
      // The task cancels itself, so that it is cancelled before it reads, with no waiting.
      withUnsafeCurrentTask { $0?.cancel() }
      return try await query.history(from: results)
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  // MARK: A corrupt archive

  private func columns(_ pairs: KeyValuePairs<String, Database.Value>) -> Database.Row {
    pairs.map { Database.Column(column: $0.key, value: $0.value) }
  }

  /// The five results of the query for one song, one snapshot and the play that is given.
  private func results(play: Database.Row) -> [[Database.Row]] {
    [
      [play],
      [
        columns([
          "itunesid": .string("1"), "name": .string("S"), "duration": .integer(1000),
          "artistid": .integer(1), "albumid": .integer(1), "tracknumber": .integer(1),
          "discnumber": .integer(1), "added": .null, "year": .integer(2024),
        ])
      ],
      [
        columns([
          "id": .integer(1), "name": .string("A"), "artistid": .integer(1),
          "compilation": .integer(0), "disccount": .integer(1), "discnumber": .integer(1),
          "trackcount": .integer(3),
        ])
      ],
      [columns(["id": .integer(1), "name": .string("Artist")])],
      [columns(["tag": .string("iTunes-V40-2026-01-01"), "date": .string("2026-01-01")])],
    ]
  }

  private func play(
    date: String = "2026-01-01T10:00:00Z", id: String = "1", tag: String = "iTunes-V40-2026-01-01"
  )
    -> Database.Row
  {
    columns([
      "date": .string(date), "itunesid": .string(id), "delta": .integer(1), "tag": .string(tag),
      "carried": .integer(0),
    ])
  }

  @Test func aPlayThatIsNotWhatTheArchiveWritesIsAnError() async throws {
    let query = ListeningHistoryQuery(policy: .all(timeZone: .gmt))
    let history = try await query.history(from: results(play: play()))
    #expect(history.count == 1)
    // The song's year is read, for the albums played through of a year's music.
    #expect(history.songs.map(\.year) == [2024])
    for bad in [play(date: "yesterday"), play(id: "2"), play(tag: "other")] {
      await #expect(throws: DatabaseError.self) {
        try await query.history(from: results(play: bad))
      }
    }
  }

  // MARK: Albums of more than one disc

  private func albumsOfPlayed(_ tracks: [Track]) async throws -> (ListeningHistory, [String: Int]) {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(
      [("iTunes-V40-2026-01-01", tracks)], in: directory)
    let store = try ArchiveStore(file: url)
    let history = try await store.listeningHistory(policy: .all(timeZone: .gmt))
    await store.close()
    let byName = Dictionary(
      uniqueKeysWithValues: history.songs.map { ($0.name, $0.album) })
    return (history, byName)
  }

  @Test func theDiscsOfAnAlbumAreOneAlbumEvenWhenTheirTrackCountsDiffer() async throws {
    let play = "2026-01-01T10:00:00Z"
    let (history, album) = try await albumsOfPlayed([
      track(
        id: 1, name: "One", album: "Double", trackNumber: 1, trackCount: 6, discCount: 2,
        discNumber: 1, playCount: 1, playDate: play),
      track(
        id: 2, name: "Two", album: "Double", trackNumber: 1, trackCount: 9, discCount: 2,
        discNumber: 2, playCount: 1, playDate: play),
    ])
    #expect(album["One"] == album["Two"])
    #expect(history.albums.filter { $0.name == "Double" }.count == 1)
  }

  @Test func theTrackCountOfEveryDiscBeingTheTotalIsTheSameAlbum() async throws {
    let play = "2026-01-01T10:00:00Z"
    let (_, album) = try await albumsOfPlayed([
      track(
        id: 1, name: "One", album: "Double", trackNumber: 1, trackCount: 47, discCount: 2,
        discNumber: 1, playCount: 1, playDate: play),
      track(
        id: 2, name: "Two", album: "Double", trackNumber: 23, trackCount: 47, discCount: 2,
        discNumber: 2, playCount: 1, playDate: play),
    ])
    #expect(album["One"] == album["Two"])
  }

  @Test func albumsOfOneDiscWithAnotherTrackCountOrAnotherDiscCountAreOtherAlbums() async throws {
    let play = "2026-01-01T10:00:00Z"
    let (history, album) = try await albumsOfPlayed([
      track(
        id: 1, name: "Original", album: "Same", trackNumber: 1, trackCount: 10, discCount: 1,
        discNumber: 1, playCount: 1, playDate: play),
      track(
        id: 2, name: "Reissue", album: "Same", trackNumber: 1, trackCount: 12, discCount: 1,
        discNumber: 1, playCount: 1, playDate: play),
      track(
        id: 3, name: "Double", album: "Same", trackNumber: 1, trackCount: 6, discCount: 2,
        discNumber: 1, playCount: 1, playDate: play),
    ])
    #expect(Set(album.values).count == 3)
    #expect(history.albums.filter { $0.name == "Same" }.count == 3)
  }

  @Test func albumsOfOneNameByAnotherOwnerAreOtherAlbums() async throws {
    let play = "2026-01-01T10:00:00Z"
    let (_, album) = try await albumsOfPlayed([
      track(
        id: 1, name: "A", album: "Hits", artist: "Band", trackNumber: 1, discCount: 2,
        discNumber: 1, playCount: 1, playDate: play),
      track(
        id: 2, name: "B", album: "Hits", artist: "Other", trackNumber: 1, discCount: 2,
        discNumber: 2, playCount: 1, playDate: play),
    ])
    #expect(album["A"] != album["B"])
  }
}

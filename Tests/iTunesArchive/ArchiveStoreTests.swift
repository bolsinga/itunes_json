//
//  ArchiveStoreTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveStoreTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles") ?? .gmt

  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "ArchiveStoreTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func track(
    id: UInt, name: String = "Song", album: String = "Album", artist: String = "Artist",
    compilation: Bool? = nil, trackNumber: Int? = nil, playCount: Int? = nil,
    playDate: String? = nil
  ) -> Track {
    Track(
      album: album, artist: artist, compilation: compilation,
      dateAdded: "2020-01-01T00:00:00Z", name: name, persistentID: id, playCount: playCount,
      playDateUTC: playDate, totalTime: 1000, trackCount: 3, trackNumber: trackNumber ?? Int(id),
      year: 2000)
  }

  /// A file archive made by the fold from `snapshots`, closed so it can be read.
  @discardableResult
  private func makeArchive(
    _ snapshots: [(String, [Track])], named name: String = "archive.db", in directory: URL
  ) async throws -> URL {
    let url = directory.appending(path: name)
    let db = try Database(context: Database.Context(storage: .file(url), loggingToken: nil))
    try await db.prepareArchive()
    var state = ArchiveState()
    for (tag, tracks) in snapshots {
      try await db.writeArchive(state.apply(iTunesArchive.Tag(tag: tag, item: tracks)))
    }
    await db.close()
    return url
  }

  /// Songs of two artists, a tie, a compilation and plays in 2025 and 2026.
  private var plays: [(String, [Track])] {
    [
      (
        "t1",
        [
          track(
            id: 1, name: "Big", album: "X", artist: "A", playCount: 10,
            playDate: "2026-03-01T10:21:22Z"),
          track(
            id: 2, name: "Small", album: "X", artist: "A", playCount: 5,
            playDate: "2026-02-03T10:11:12Z"),
          track(
            id: 3, name: "Old", album: "Y", artist: "B", playCount: 7,
            playDate: "2025-06-01T10:31:32Z"),
          track(
            id: 4, name: "Zed", album: "Z", artist: "D", playCount: 5,
            playDate: "2026-04-01T10:41:42Z"),
          track(
            id: 5, name: "Comp", album: "Hits", artist: "C", compilation: true, playCount: 4,
            playDate: "2026-05-01T10:51:52Z"),
          track(id: 6, name: "Unplayed", album: "Y", artist: "B"),
        ]
      )
    ]
  }

  // MARK: Counts

  @Test func countsAreWhatAPersonSees() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    #expect(
      try await store.counts() == ArchiveCounts(artists: 4, songs: 6, albums: 4, plays: 31))
    await store.close()
  }

  @Test func anEmptyArchiveAnswersEveryQuestion() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive([], in: directory))

    #expect(try await store.counts() == ArchiveCounts(artists: 0, songs: 0, albums: 0, plays: 0))
    for subject in RankingSubject.allCases {
      #expect(try await store.top(subject, in: .allTime, limit: 10).isEmpty)
      #expect(try await store.top(subject, in: .year(2026), limit: 10).isEmpty)
    }
    #expect(try await store.playYears().isEmpty)
    await store.close()
  }

  // MARK: Rankings

  @Test func songsAreRankedByPlaysAndTiesByName() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let top = try await store.top(.song, in: .allTime, limit: 10)
    #expect(top.map(\.title) == ["Big", "Old", "Small", "Zed", "Comp"])
    #expect(top.map(\.rank) == [1, 2, 3, 4, 5])
    #expect(top.map(\.plays) == [10, 7, 5, 5, 4])
    #expect(top[0].artist == "A")
    #expect(top[0].album == "X")
    #expect(Set(top.map(\.id)).count == top.count)
    await store.close()
  }

  @Test func artistsAddTheirSongsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let top = try await store.top(.artist, in: .allTime, limit: 10)
    #expect(top.map(\.title) == ["A", "B", "D", "C"])
    #expect(top.map(\.plays) == [15, 7, 5, 4])
    #expect(top.allSatisfy { $0.artist == nil && $0.album == nil })
    await store.close()
  }

  @Test func aCompilationIsReportedWithNoArtistAndItsSongKeepsItsOwn() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    let albums = try await store.top(.album, in: .allTime, limit: 10)
    #expect(albums.map(\.title) == ["X", "Y", "Z", "Hits"])
    #expect(albums.map(\.artist) == ["A", "B", "D", nil])
    #expect(albums.map(\.plays) == [15, 7, 5, 4])

    let song = try #require(
      try await store.top(.song, in: .allTime, limit: 10).first { $0.title == "Comp" })
    #expect(song.artist == "C")
    #expect(song.album == "Hits")
    await store.close()
  }

  @Test func theLimitCutsTheList() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(file: try await makeArchive(plays, in: directory))

    #expect(try await store.top(.song, in: .allTime, limit: 2).map(\.title) == ["Big", "Old"])
    #expect(try await store.top(.song, in: .allTime, limit: 0).isEmpty)
    #expect(try await store.top(.song, in: .allTime, limit: -1).isEmpty)
    await store.close()
  }

  @Test func aYearOnlyCountsItsPlays() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try ArchiveStore(
      file: try await makeArchive(plays, in: directory), timeZone: .gmt)

    #expect(
      try await store.top(.song, in: .year(2026), limit: 10).map(\.title)
        == ["Big", "Small", "Zed", "Comp"])
    #expect(try await store.top(.song, in: .year(2025), limit: 10).map(\.title) == ["Old"])
    #expect(try await store.top(.artist, in: .year(2025), limit: 10).map(\.plays) == [7])
    #expect(try await store.top(.song, in: .year(2024), limit: 10).isEmpty)
    #expect(try await store.playYears() == [2025, 2026])
    await store.close()
  }

  @Test func aYearIsInTheStoresTimeZone() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // 3 am UTC on January 1 is the evening of December 31 in Los Angeles.
    let url = try await makeArchive(
      [("t1", [track(id: 1, name: "Midnight", playCount: 3, playDate: "2026-01-01T03:04:05Z")])],
      in: directory)

    let utc = try ArchiveStore(file: url, timeZone: .gmt)
    #expect(try await utc.top(.song, in: .year(2026), limit: 10).map(\.title) == ["Midnight"])
    #expect(try await utc.top(.song, in: .year(2025), limit: 10).isEmpty)
    #expect(try await utc.playYears() == [2026])
    await utc.close()

    let pacific = try ArchiveStore(file: url, timeZone: Self.pacific)
    #expect(try await pacific.top(.song, in: .year(2026), limit: 10).isEmpty)
    #expect(try await pacific.top(.song, in: .year(2025), limit: 10).map(\.title) == ["Midnight"])
    #expect(try await pacific.playYears() == [2025])
    await pacific.close()
  }

  // MARK: Successors

  @Test func aSongThatASuccessorReplacedIsNotCounted() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // Song 20 is replaced by song 21, which carries its plays.
    let url = try await makeArchive(
      [
        (
          "t1",
          [
            track(
              id: 20, name: "Moved", artist: "M", trackNumber: 1, playCount: 3,
              playDate: "2026-01-15T10:51:52Z")
          ]
        ),
        ("t2", [track(id: 21, name: "Moved", artist: "M", trackNumber: 1)]),
        (
          "t3",
          [
            track(
              id: 21, name: "Moved", artist: "M", trackNumber: 1, playCount: 1,
              playDate: "2026-02-20T10:01:02Z")
          ]
        ),
      ], in: directory)
    let store = try ArchiveStore(file: url)

    let successors = try Database(
      context: Database.Context(storage: .file(url), loggingToken: nil, readOnly: true))
    let replaced = try await successors.query("SELECT COUNT(*) AS n FROM successors")
    #expect(try replaced[0].int("n") == 1)
    await successors.close()

    let counts = try await store.counts()
    #expect(counts.songs == 1)
    #expect(counts.artists == 1)
    let top = try await store.top(.song, in: .allTime, limit: 10)
    #expect(top.count == 1)
    #expect(top[0].plays == counts.plays)
    #expect(try await store.top(.artist, in: .allTime, limit: 10).map(\.plays) == [counts.plays])
    await store.close()
  }

  // MARK: The file

  @Test func aMissingArchiveThrows() throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    #expect(throws: ArchiveRunError.self) {
      _ = try ArchiveStore(file: directory.appending(path: "missing.db"))
    }
  }

  @Test func theStoreReadsTheFileThatReplacedItsFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let store = try ArchiveStore(file: url)
    #expect(try await store.counts().songs == 6)

    let replacement = try await makeArchive(
      [("t1", [track(id: 1, playCount: 2, playDate: "2026-03-01T10:21:22Z")])],
      named: "replacement.db", in: directory)
    #expect(rename(replacement.path, url.path) == 0)

    #expect(
      try await store.counts() == ArchiveCounts(artists: 1, songs: 1, albums: 1, plays: 2))
    await store.close()
  }

  @Test func theStoreDoesNotChangeTheFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = try await makeArchive(plays, in: directory)
    let before = try Data(contentsOf: url)

    let store = try ArchiveStore(file: url)
    _ = try await store.counts()
    _ = try await store.top(.song, in: .year(2026), limit: 3)
    _ = try await store.playYears()
    await store.close()

    #expect(try Data(contentsOf: url) == before)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["archive.db"])
  }

  // MARK: Queries

  /// A renamed column or table fails here, and not in a window.
  @Test func everyQueryPreparesAgainstTheSchema() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()

    _ = try await db.query(Counts().sql)
    for subject in RankingSubject.allCases {
      for period in [PlayPeriod.allTime, .year(2026)] {
        let query = try TopPlays(subject: subject, period: period, limit: 5)
        _ = try await db.query(query.sql, arguments: query.arguments)
      }
    }
    _ = try await db.query(PlayYears().sql)
    await db.close()
  }

  @Test func theTopQueryLooksUpPlaysByIndex() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()
    let query = try TopPlays(subject: .song, period: .year(2026), limit: 5)

    let plan = try await db.query("EXPLAIN QUERY PLAN \(query.sql)", arguments: query.arguments)
    let details = try plan.map { try $0.string("detail") }
    #expect(details.contains { $0.hasPrefix("SEARCH p USING INDEX") })
    await db.close()
  }
}

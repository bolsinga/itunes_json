//
//  CatalogMirrorTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct CatalogMirrorTests {
  private func track(
    id: UInt, name: String = "Song", album: String? = "Album", artist: String = "Artist",
    sortArtist: String? = nil, trackCount: Int = 2, trackNumber: Int? = nil, playCount: Int? = nil,
    playDate: String? = nil
  ) -> Track {
    Track(
      album: album, artist: artist, dateAdded: "2020-01-01T00:00:00Z", name: "\(name) \(id)",
      persistentID: id, playCount: playCount, playDateUTC: playDate, sortArtist: sortArtist,
      totalTime: 1000, trackCount: trackCount, trackNumber: trackNumber ?? Int(id), year: 2000)
  }

  private func database() async throws -> Database {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.prepareArchive()
    return db
  }

  private func query(_ db: Database, _ sql: String) async throws -> [[String]] {
    try await db.execute(query: sql, arguments: []).first?.map { $0.map(\.value.description) }
      ?? []
  }

  private func write(
    _ db: Database, _ state: inout ArchiveState, _ tag: String, _ tracks: [Track]
  ) async throws {
    try await db.writeArchive(state.apply(iTunesArchive.Tag(tag: tag, item: tracks)))
  }

  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "CatalogMirrorTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func snapshots(_ items: [(String, [Track])]) -> Snapshots {
    Snapshots(
      items: items.map { iTunesArchive.Tag(tag: $0.0, item: $0.1) }, ending: .finish)
  }

  private func totalChanges(_ db: Database) async throws -> Int {
    Int(try await query(db, "SELECT total_changes()")[0][0]) ?? 0
  }

  @Test func aSnapshotThatChangesNothingWritesNoRowsOfTheCatalog() async throws {
    let db = try await database()
    var state = ArchiveState()
    let tracks = (1...200).map { track(id: UInt($0), name: "Song \($0)") }
    let before = try await totalChanges(db)
    try await write(db, &state, "t1", tracks)
    let first = try await totalChanges(db) - before
    try await write(db, &state, "t2", tracks)
    let second = try await totalChanges(db) - before - first

    // The first one writes the artist, the album and each song, and the second one only what
    // every snapshot writes: the last tag, the snapshot and what the next one needs.
    #expect(first > 200)
    #expect(second < 12, "\(second) rows")
    #expect(try await query(db, "SELECT COUNT(*) FROM songs") == [["200"]])
  }

  @Test func aSongThatLeavesAndReturnsUnchangedIsNotRemoved() async throws {
    let db = try await database()
    var state = ArchiveState()
    let both = [track(id: 1), track(id: 2)]
    try await write(db, &state, "t1", both)
    try await write(db, &state, "t2", [track(id: 2)])
    #expect(try await query(db, "SELECT itunesid, lastseen FROM removedsongs") == [["1", "t1"]])
    #expect(
      try await query(db, "SELECT itunesid, lastseen FROM songlastseen ORDER BY itunesid")
        == [["1", "t1"], ["2", "t2"]])

    // It comes back with the same name, artist and album, and is not removed any more.
    try await write(db, &state, "t3", both)
    #expect(try await query(db, "SELECT itunesid FROM removedsongs").isEmpty)
    #expect(try await query(db, "SELECT COUNT(*) FROM songsgone") == [["0"]])
    #expect(
      try await query(db, "SELECT itunesid, lastseen FROM songlastseen ORDER BY itunesid")
        == [["1", "t3"], ["2", "t3"]])
  }

  @Test func aSongThatChangesIsWrittenAndTheRestAreNot() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1), track(id: 2)])
    try await write(
      db, &state, "t2", [track(id: 1, name: "Renamed", sortArtist: "Artist, The"), track(id: 2)])
    #expect(
      try await query(db, "SELECT itunesid, name FROM songs ORDER BY itunesid")
        == [["1", "Renamed 1"], ["2", "Song 2"]])
    // The sort name of an artist changes the row of the artist and not its id.
    #expect(
      try await query(db, "SELECT id, name, sortname FROM artists") == [
        ["1", "Artist", "Artist, The"]
      ])
  }

  @Test func aRolledBackSnapshotLeavesTheCatalogRight() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1)])

    // The new artist is written before the album that has no name makes the snapshot fail.
    var failing = state
    let bad = failing.apply(
      iTunesArchive.Tag(
        tag: "t2",
        item: [track(id: 1), track(id: 2, artist: "New"), track(id: 3, album: nil)]))
    await #expect(throws: ArchiveWriteError.noAlbumName(persistentID: 3)) {
      try await db.writeArchive(bad)
    }
    #expect(try await query(db, "SELECT name FROM artists") == [["Artist"]])

    // A snapshot with the same new artist is written as if nothing had been tried.
    try await write(db, &state, "t2", [track(id: 1), track(id: 2, artist: "New")])
    #expect(
      try await query(db, "SELECT id, name FROM artists ORDER BY id") == [
        ["1", "Artist"], ["2", "New"],
      ])
    #expect(
      try await query(
        db, "SELECT s.itunesid, a.name FROM songs s JOIN artists a ON a.id = s.artistid ORDER BY 1"
      ) == [["1", "Artist"], ["2", "New"]])
  }

  @Test func aSnapshotThatFailsAfterTheCatalogWasWrittenLeavesTheCatalogRight() async throws {
    let db = try await database()
    var state = ArchiveState()
    let first = "2026-03-01T10:21:22Z"
    let second = "2026-03-09T10:31:32Z"
    try await write(db, &state, "t1", [track(id: 1, playCount: 3, playDate: first)])

    // The new artist and the new song are written, and then the play of song 1 is refused,
    // because the archive already has a play of it at that date.
    var failing = state
    let bad = failing.apply(
      iTunesArchive.Tag(
        tag: "t2",
        item: [
          track(id: 1, playCount: 4, playDate: second), track(id: 2, artist: "New"),
        ]))
    try await db.execute(
      "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('1', '\(second)', 1, 4, 'x')")
    await #expect(throws: DatabaseError.self) { try await db.writeArchive(bad) }
    #expect(try await query(db, "SELECT name FROM artists") == [["Artist"]])
    #expect(try await query(db, "SELECT itunesid FROM songs") == [["1"]])

    // The snapshot is written, with the same artist and song, as if nothing had been tried.
    try await write(
      db, &state, "t2", [track(id: 1, playCount: 3, playDate: first), track(id: 2, artist: "New")])
    #expect(
      try await query(db, "SELECT id, name FROM artists ORDER BY id") == [
        ["1", "Artist"], ["2", "New"],
      ])
    #expect(
      try await query(
        db, "SELECT s.itunesid, a.name FROM songs s JOIN artists a ON a.id = s.artistid ORDER BY 1"
      ) == [["1", "Artist"], ["2", "New"]])
  }

  @Test func anAlbumThatWasRemovedCanComeBack() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, album: "First")])
    try await write(db, &state, "t2", [track(id: 1, album: "Second")])
    #expect(try await query(db, "SELECT name FROM albums") == [["Second"]])
    // The album of the first snapshot is the same album again.
    try await write(db, &state, "t3", [track(id: 1, album: "First")])
    #expect(try await query(db, "SELECT name FROM albums") == [["First"]])
    #expect(
      try await query(
        db, "SELECT s.itunesid, al.name FROM songs s JOIN albums al ON al.id = s.albumid")
        == [["1", "First"]])
    #expect(
      try await query(db, "SELECT code FROM findings WHERE code = 'albumRemoved'")
        == [["albumRemoved"], ["albumRemoved"]])
  }

  /// A history in which songs leave and return, an album changes and an artist is renamed.
  private var history: [(String, [Track])] {
    [
      ("iTunes-V40-2026-01-01", [track(id: 1), track(id: 2), track(id: 3, album: "Other")]),
      ("iTunes-V40-2026-01-02", [track(id: 2), track(id: 3, album: "Other")]),
      (
        "iTunes-V40-2026-01-03",
        [track(id: 1), track(id: 2, name: "Renamed"), track(id: 3, album: "Other")]
      ),
      ("iTunes-V40-2026-01-04", [track(id: 1, artist: "Renamed Artist"), track(id: 2)]),
      (
        "iTunes-V40-2026-01-05",
        [track(id: 1), track(id: 2, album: "Other"), track(id: 4, trackCount: 5)]
      ),
    ]
  }

  @Test func anUpdateOfAFileIsEqualToARebuild() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    func open(_ name: String) throws -> Database {
      try Database(
        context: Database.Context(
          storage: .file(directory.appending(path: name)), loggingToken: nil)
      )
    }

    // In one run.
    let rebuilt = try open("rebuilt.db")
    _ = try await rebuilt.archiveSnapshots(snapshots(history), total: history.count)

    // In runs of one or two snapshots, each of which reads the catalog from the file.
    let updated = try open("updated.db")
    var applied = 0
    for part in [[0], [1, 2], [3], [4]] {
      let database = try open("updated.db")
      _ = try await database.archiveSnapshots(
        snapshots(part.map { history[$0] }), total: part.count)
      applied += part.count
      await database.close()
    }
    #expect(applied == history.count)

    let differences = try await updated.archiveDifferences(
      rebuiltAt: directory.appending(path: "rebuilt.db").path)
    #expect(differences.isEmpty, "\(differences)")
    // So that it is not equal for having little in it.
    // Song 1 left and came back, and song 3 left after the third snapshot and did not.
    #expect(
      try await query(rebuilt, "SELECT itunesid, lastseen FROM songsgone") == [
        ["3", "iTunes-V40-2026-01-03"]
      ])
    #expect(
      try await query(rebuilt, "SELECT COUNT(*) FROM findings WHERE code = 'albumRemoved'")
        != [["0"]])
    await updated.close()
    await rebuilt.close()
  }

  @Test func aGoneSongIsWrittenAsOfTheSnapshotBeforeItLeft() async throws {
    let db = try await database()
    _ = try await db.archiveSnapshots(snapshots(Array(history.prefix(2))), total: 2)
    #expect(
      try await query(db, "SELECT itunesid, lastseen FROM removedsongs") == [
        ["1", "iTunes-V40-2026-01-01"]
      ])
  }
}

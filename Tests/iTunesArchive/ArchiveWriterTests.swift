//
//  ArchiveWriterTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveWriterTests {
  // Minutes and seconds vary, because dates 1 to 4 whole hours apart read as the same date.
  private static let feb3 = "2026-02-03T10:11:12Z"
  private static let mar1 = "2026-03-01T10:21:22Z"
  private static let mar9 = "2026-03-09T10:31:32Z"

  private func track(
    id: UInt, name: String = "Song", album: String? = "Album", albumArtist: String? = nil,
    artist: String? = "Artist", compilation: Bool? = nil,
    dateAdded: String? = "2020-01-01T00:00:00Z",
    playCount: Int? = nil, playDate: String? = nil, releaseDate: String? = nil,
    sortAlbum: String? = nil, sortArtist: String? = nil, trackCount: Int? = 2,
    trackNumber: Int? = 1, genre: String? = nil
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, compilation: compilation,
      dateAdded: dateAdded, genre: genre, name: name, persistentID: id, playCount: playCount,
      playDateUTC: playDate, releaseDate: releaseDate, sortAlbum: sortAlbum, sortArtist: sortArtist,
      totalTime: 1000, trackCount: trackCount, trackNumber: trackNumber, year: 2000)
  }

  private func snapshot(_ tag: String, _ tracks: [Track]) -> iTunesArchive.Tag<[Track]> {
    iTunesArchive.Tag(tag: tag, item: tracks)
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
    try await db.writeArchive(state.apply(snapshot(tag, tracks)))
  }

  // MARK: Schema

  @Test func schemaIsCreatedOnceAndHasTheTablesAndViews() async throws {
    let db = try await database()
    try await db.prepareArchive()
    let names = try await query(
      db, "SELECT name FROM sqlite_master WHERE type IN ('table', 'view') ORDER BY name")
    for name in [
      "added", "albums", "archivestate", "artists", "findings", "lastplays", "playstate", "plays",
      "playsbeforeadded", "dateaddedchanges", "dateaddedchangebatches", "released", "removedsongs",
      "sharedplaydates", "snapshots", "songs", "successors",
      "finalsuccessors",
      "tracks",
    ] {
      #expect(names.contains([name]), "\(name)")
    }
    #expect(!names.contains(["artistids"]))
    #expect(!names.contains(["albumids"]))
    #expect(
      try await query(db, "SELECT value FROM archivestate WHERE key = 'schemaversion'")
        == [[ArchiveSchema.version]])
    #expect(try await db.archiveLastTag() == nil)
  }

  @Test func playsRejectBadRows() async throws {
    let db = try await database()
    try await db.execute(
      "INSERT INTO artists (name) VALUES ('A'); INSERT INTO albums (artistid, name, trackcount, disccount, discnumber, compilation) VALUES (1, 'B', 1, 1, 1, 0); INSERT INTO songs (itunesid, name, artistid, albumid, tracknumber, year, duration, lastseen) VALUES ('1', 'S', 1, 1, 1, 2000, 10, 't');"
    )
    try await db.execute(
      "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('1', 'd', 2, 2, 't')")
    // The same song and date.
    await #expect(throws: DatabaseError.self) {
      try await db.execute(
        "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('1', 'd', 1, 3, 't')")
    }
    // A delta of 0, and a total that is less than the delta.
    await #expect(throws: DatabaseError.self) {
      try await db.execute(
        "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('1', 'e', 0, 3, 't')")
    }
    await #expect(throws: DatabaseError.self) {
      try await db.execute(
        "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('1', 'f', 3, 2, 't')")
    }
    // A song that is not there.
    await #expect(throws: DatabaseError.self) {
      try await db.execute(
        "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES ('9', 'g', 1, 1, 't')")
    }
  }

  // MARK: Writer

  @Test func firstSnapshotIsWritten() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [
        track(
          id: 1, name: "One", playCount: 12, playDate: Self.feb3,
          releaseDate: "2019-05-05T05:05:05Z",
          sortArtist: "Artist, The"),
        track(id: 2, name: "Two"),
      ])
    #expect(
      try await query(db, "SELECT name, sortname FROM artists") == [["Artist", "Artist, The"]])
    #expect(
      try await query(db, "SELECT name, trackcount, disccount, discnumber, compilation FROM albums")
        == [["Album", "2", "1", "1", "0"]])
    #expect(
      try await query(db, "SELECT itunesid, name, lastseen FROM songs ORDER BY itunesid")
        == [["1", "One", "t1"], ["2", "Two", "t1"]])
    #expect(
      try await query(db, "SELECT itunesid, date, delta, count, tag FROM plays")
        == [["1", Self.feb3, "12", "12", "t1"]])
    #expect(
      try await query(db, "SELECT itunesid, seencount, seendate FROM playstate")
        == [["1", "12", Self.feb3]])
    #expect(
      try await query(db, "SELECT itunesid, date FROM added ORDER BY itunesid")
        == [["1", "2020-01-01T00:00:00Z"], ["2", "2020-01-01T00:00:00Z"]])
    #expect(
      try await query(db, "SELECT itunesid, date FROM released") == [["1", "2019-05-05T05:05:05Z"]])
    #expect(try await db.archiveLastTag() == "t1")
    #expect(try await query(db, "PRAGMA foreign_key_check").isEmpty)
  }

  @Test func laterSnapshotsAddPlaysAndFindings() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, playCount: 40, playDate: Self.mar1)])
    try await write(db, &state, "t2", [track(id: 1, playCount: 43, playDate: Self.mar9)])
    // A reset, then plays.
    try await write(
      db, &state, "t3", [track(id: 1, playCount: 2, playDate: "2026-03-20T10:41:42Z")])
    #expect(
      try await query(db, "SELECT delta, count, tag FROM plays ORDER BY id")
        == [["40", "40", "t1"], ["3", "43", "t2"], ["2", "45", "t3"]])
    #expect(
      try await query(db, "SELECT tag, itunesid, code FROM findings") == [
        ["t3", "1", "countReset"]
      ])
    // The total is the running sum of the deltas.
    #expect(
      try await query(
        db,
        "SELECT COUNT(*) FROM plays p WHERE p.count != (SELECT SUM(delta) FROM plays q WHERE q.itunesid = p.itunesid AND q.id <= p.id)"
      ) == [["0"]])
    #expect(try await query(db, "SELECT count FROM lastplays") == [["45"]])
  }

  @Test func musicCountIsKeptNextToTheDerivedTotal() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, playCount: 40, playDate: Self.mar1)])
    #expect(try await query(db, "SELECT musiccount FROM playstate") == [["40"]])
    #expect(try await query(db, "SELECT itunesid FROM lostplays").isEmpty)
    // Music drops the count and the song is played, which is a reset and a play.
    try await write(db, &state, "t2", [track(id: 1, playCount: 3, playDate: Self.mar9)])
    #expect(try await query(db, "SELECT musiccount FROM playstate") == [["3"]])
    #expect(try await query(db, "SELECT count, musiccount FROM lastplays") == [["43", "3"]])
    #expect(
      try await query(db, "SELECT itunesid, playcount, musiccount, lost FROM lostplays")
        == [["1", "43", "3", "40"]])
    #expect(
      try await query(db, "SELECT playcount, musicplaycount FROM tracks") == [
        ["40", "3"], ["43", "3"],
      ])
    // Music drops the count to 0 and keeps the date.
    try await write(db, &state, "t3", [track(id: 1, playCount: 0, playDate: Self.mar9)])
    #expect(try await query(db, "SELECT musiccount FROM playstate") == [["0"]])
    #expect(try await query(db, "SELECT lost FROM lostplays") == [["43"]])
  }

  @Test func musicCountIsKeptForAPlayThatIsWaitingForALaterDate() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, playCount: 40, playDate: Self.mar1)])
    // The count goes up and the date does not move, so the play waits.
    try await write(db, &state, "t2", [track(id: 1, playCount: 41, playDate: Self.mar1)])
    #expect(
      try await query(db, "SELECT seencount, musiccount FROM playstate") == [["40", "41"]])
    #expect(try await query(db, "SELECT count, musiccount FROM lastplays") == [["40", "41"]])
    // The derived total is lower than Music's count, which is not a lost play.
    #expect(try await query(db, "SELECT itunesid FROM lostplays").isEmpty)
  }

  @Test func archiveOfAnotherSchemaVersionIsRefused() async throws {
    let db = try await database()
    try await db.execute("UPDATE archivestate SET value = '1' WHERE key = 'schemaversion'")
    await #expect(
      throws: ArchiveWriteError.schemaVersion(found: "1", expected: ArchiveSchema.version)
    ) {
      try await db.prepareArchive()
    }
  }

  @Test func songThatWasReplacedHasASuccessorAndLeavesTheTracksView() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, playCount: 5, playDate: Self.mar1)])
    try await write(db, &state, "t2", [track(id: 2)])
    try await write(db, &state, "t3", [track(id: 3)])
    try await write(db, &state, "t4", [track(id: 4, playCount: 1, playDate: Self.mar9)])
    #expect(
      try await query(db, "SELECT itunesid, successor, tag, carried FROM successors ORDER BY 1")
        == [["1", "2", "t2", "5"], ["2", "3", "t3", "5"], ["3", "4", "t4", "5"]])
    // The last one is where the chain ends.
    #expect(
      try await query(db, "SELECT itunesid, successor FROM finalsuccessors ORDER BY 1")
        == [["1", "4"], ["2", "4"], ["3", "4"]])
    #expect(try await query(db, "SELECT DISTINCT itunesid FROM tracks") == [["4"]])
    // The plays of the first song were carried along the chain, and the last one adds to them.
    #expect(
      try await query(db, "SELECT itunesid, count FROM lastplays ORDER BY 1")
        == [["1", "5"], ["2", "5"], ["3", "5"], ["4", "6"]])
  }

  @Test func playsBeforeTheDateAddedAreListed() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [
        track(id: 1, dateAdded: "2026-04-01T10:00:00Z", playCount: 2, playDate: Self.mar1),
        track(id: 2, name: "Other", playCount: 1, playDate: Self.mar9, trackNumber: 2),
      ])
    #expect(
      try await query(db, "SELECT itunesid, name, artist, firstplay, added FROM playsbeforeadded")
        == [["1", "Song", "Artist", Self.mar1, "2026-04-01T10:00:00Z"]])
  }

  @Test func dateAddedChangesAreKeptWithTheShiftAndTheContext() async throws {
    let db = try await database()
    var state = ArchiveState()
    func added(_ date: String) -> Track {
      var track = track(id: 1, dateAdded: date)
      track.kind = "AAC audio file"
      track.trackType = "File"
      track.dateModified = "2024-01-01T00:00:00Z"
      return track
    }
    try await write(db, &state, "t1", [added("2009-02-09T05:08:55Z")])
    // An hour later, less 5 seconds.
    try await write(db, &state, "t2", [added("2009-02-09T06:08:50Z")])
    // Then 3 seconds earlier than that.
    try await write(db, &state, "t3", [added("2009-02-09T06:08:47Z")])
    #expect(
      try await query(
        db,
        "SELECT tag, kept, previous, now, shift, hours, residual, datemodified, kind, tracktype FROM dateaddedchanges ORDER BY id"
      ) == [
        [
          "t2", "2009-02-09T05:08:55Z", "2009-02-09T05:08:55Z", "2009-02-09T06:08:50Z", "3595", "1",
          "-5", "2024-01-01T00:00:00Z", "AAC audio file", "File",
        ],
        [
          "t3", "2009-02-09T05:08:55Z", "2009-02-09T06:08:50Z", "2009-02-09T06:08:47Z", "-3", "0",
          "-3", "2024-01-01T00:00:00Z", "AAC audio file", "File",
        ],
      ])
    #expect(
      try await query(db, "SELECT tag, class, songs FROM dateaddedchangebatches ORDER BY tag")
        == [["t2", "hours and seconds", "1"], ["t3", "seconds", "1"]])
  }

  @Test func purchasedTrackHasItsLatestDateAddedInTheArchive() async throws {
    let db = try await database()
    var state = ArchiveState()
    func purchased(_ date: String) -> Track {
      var track = track(id: 1, dateAdded: date)
      track.kind = "Purchased AAC audio file"
      return track
    }
    try await write(db, &state, "t1", [purchased("2020-01-01T00:00:01Z")])
    try await write(db, &state, "t2", [purchased("2021-06-01T00:00:01Z")])
    #expect(
      try await query(db, "SELECT itunesid, date FROM added")
        == [["1", "2021-06-01T00:00:01Z"]])
    #expect(
      try await query(db, "SELECT kept, now, adopted FROM dateaddedchanges")
        == [["2020-01-01T00:00:01Z", "2021-06-01T00:00:01Z", "1"]])
  }

  @Test func genreIsTheNewestOneTheSongHad() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [track(id: 1, genre: "Rock"), track(id: 2, name: "Other", trackNumber: 2, genre: "Jazz")])
    // Music changes one, clears the other.
    try await write(
      db, &state, "t2",
      [track(id: 1, genre: "Alternative"), track(id: 2, name: "Other", trackNumber: 2)])
    #expect(
      try await query(db, "SELECT itunesid, genre FROM songs ORDER BY itunesid")
        == [["1", "Alternative"], ["2", ""]])
    // A song that is gone keeps the genre it had last.
    try await write(db, &state, "t3", [track(id: 2, name: "Other", trackNumber: 2, genre: "Pop")])
    #expect(
      try await query(db, "SELECT itunesid, genre FROM songs ORDER BY itunesid")
        == [["1", "Alternative"], ["2", "Pop"]])
    #expect(
      try await query(db, "SELECT genre FROM tracks ORDER BY itunesid") == [
        ["Alternative"], ["Pop"],
      ]
    )
  }

  @Test func songThatLeavesStaysAndIsListedAsRemoved() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [track(id: 1, playCount: 5, playDate: Self.mar1), track(id: 2, name: "Other")])
    try await write(db, &state, "t2", [track(id: 2, name: "Other")])
    #expect(
      try await query(db, "SELECT itunesid, lastseen FROM songs ORDER BY itunesid")
        == [["1", "t1"], ["2", "t2"]])
    #expect(try await query(db, "SELECT itunesid FROM removedsongs") == [["1"]])
    #expect(try await query(db, "SELECT count FROM plays") == [["5"]])
  }

  @Test func compilationBecomesOneAlbumOwnedByVariousArtists() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [
        track(id: 1, name: "A", album: "Hits", artist: "First", compilation: true),
        track(id: 2, name: "B", album: "Hits", artist: "Second", compilation: true, trackNumber: 2),
      ])
    #expect(
      try await query(
        db, "SELECT ar.name, al.name FROM albums al JOIN artists ar ON ar.id = al.artistid")
        == [["Various Artists", "Hits"]])
    #expect(
      try await query(
        db, "SELECT s.itunesid, a.name FROM songs s JOIN artists a ON a.id = s.artistid ORDER BY 1")
        == [["1", "First"], ["2", "Second"]])
    // A compilation by several artists has no Album Artist, and that is not a finding.
    #expect(try await query(db, "SELECT code FROM findings").isEmpty)
  }

  @Test func albumAndArtistThatNoSongUsesAreRemovedWithAFinding() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, artist: "Old Name", sortAlbum: "Album, The")])
    // The artist is renamed and the album gets a different track count.
    try await write(db, &state, "t2", [track(id: 1, artist: "New Name", trackCount: 3)])
    #expect(try await query(db, "SELECT name FROM artists") == [["New Name"]])
    #expect(try await query(db, "SELECT trackcount FROM albums") == [["3"]])
    let findings = try await query(
      db, "SELECT tag, itunesid, code, detail FROM findings ORDER BY id")
    #expect(findings.map { $0[2] } == ["albumRemoved", "artistRemoved"])
    #expect(findings.allSatisfy { $0[0] == "t2" && $0[1] == "NULL" })
    #expect(
      findings[0][3]
        == "owner=\"Old Name\" name=\"Album\" sortname=\"Album, The\" trackcount=2 disccount=1 discnumber=1 compilation=0"
    )
    #expect(findings[1][3] == "name=\"Old Name\" sortname=\"\"")
  }

  @Test func discsWithDifferentNamesAreLoggedOnceWhileTheyStay() async throws {
    let db = try await database()
    var state = ArchiveState()
    let discs = [
      Track(
        album: "White Album [Disc 1]", artist: "Artist", discCount: 2, discNumber: 1, name: "One",
        persistentID: 1, totalTime: 1000, trackCount: 1, trackNumber: 1, year: 2000),
      Track(
        album: "White Album [Disc 2]", artist: "Artist", discCount: 2, discNumber: 2, name: "Two",
        persistentID: 2, totalTime: 1000, trackCount: 1, trackNumber: 1, year: 2000),
    ]
    try await write(db, &state, "t1", discs)
    try await write(db, &state, "t2", discs)
    #expect(
      try await query(
        db, "SELECT tag, itunesid, code FROM findings WHERE code = 'discNameMismatch'")
        == [["t1", "NULL", "discNameMismatch"]])

    // Both discs get one name, so there is nothing to find, and the albums are still two rows.
    try await write(
      db, &state, "t3",
      [
        Track(
          album: "White Album", artist: "Artist", discCount: 2, discNumber: 1, name: "One",
          persistentID: 1, totalTime: 1000, trackCount: 1, trackNumber: 1, year: 2000),
        Track(
          album: "White Album", artist: "Artist", discCount: 2, discNumber: 2, name: "Two",
          persistentID: 2, totalTime: 1000, trackCount: 1, trackNumber: 1, year: 2000),
      ])
    #expect(
      try await query(db, "SELECT name, discnumber FROM albums ORDER BY discnumber") == [
        ["White Album", "1"], ["White Album", "2"],
      ])
    #expect(
      try await query(db, "SELECT COUNT(*) FROM findings WHERE code = 'discNameMismatch'")
        == [["1"]])
  }

  @Test func aRenamedAlbumMovesItsSongsAndKeepsTheirPlays() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [
        track(id: 1, album: "Old Album", playCount: 3, playDate: Self.feb3),
        track(id: 2, album: "Old Album", trackNumber: 2),
      ])
    try await write(
      db, &state, "t2",
      [
        track(id: 1, album: "New Album", playCount: 4, playDate: Self.mar1),
        track(id: 2, album: "New Album", trackNumber: 2),
      ])
    #expect(try await query(db, "SELECT name FROM albums") == [["New Album"]])
    #expect(
      try await query(
        db, "SELECT s.itunesid, al.name FROM songs s JOIN albums al ON al.id = s.albumid ORDER BY 1"
      ) == [["1", "New Album"], ["2", "New Album"]])
    // The plays belong to the song, so the rename does not touch them.
    #expect(
      try await query(db, "SELECT itunesid, SUM(delta) FROM plays GROUP BY itunesid")
        == [["1", "4"]])
    // The old album is logged with its whole row, and the rename is not a split.
    let findings = try await query(db, "SELECT tag, itunesid, code, detail FROM findings")
    #expect(
      findings == [
        [
          "t2", "NULL", "albumRemoved",
          "owner=\"Artist\" name=\"Old Album\" sortname=\"\" trackcount=2 disccount=1 discnumber=1 compilation=0",
        ]
      ])
  }

  @Test func anAlbumWithOnlySomeSongsRenamedIsTwoAlbumsUntilTheRest() async throws {
    let db = try await database()
    var state = ArchiveState()
    let first = track(id: 1, album: "Old Album")
    let second = track(id: 2, album: "Old Album", trackNumber: 2)
    try await write(db, &state, "t1", [first, second])
    try await write(
      db, &state, "t2", [track(id: 1, album: "New Album"), second])
    #expect(
      try await query(db, "SELECT name FROM albums ORDER BY name")
        == [["New Album"], ["Old Album"]])
    #expect(try await query(db, "SELECT code FROM findings").isEmpty)

    try await write(
      db, &state, "t3",
      [track(id: 1, album: "New Album"), track(id: 2, album: "New Album", trackNumber: 2)])
    #expect(try await query(db, "SELECT name FROM albums") == [["New Album"]])
    #expect(try await query(db, "SELECT code FROM findings") == [["albumRemoved"]])
  }

  @Test func albumsWithTheSameTitleAndADifferentSuffixAreLoggedOnce() async throws {
    let db = try await database()
    var state = ArchiveState()
    let albums = [
      Track(
        album: "Fade", artist: "Yo La Tengo", name: "One", persistentID: 1, totalTime: 1000,
        trackCount: 1, trackNumber: 1, year: 2000),
      Track(
        album: "Fade (Bonus)", artist: "Yo La Tengo", name: "Two", persistentID: 2,
        totalTime: 1000, trackCount: 1, trackNumber: 1, year: 2000),
    ]
    try await write(db, &state, "t1", albums)
    try await write(db, &state, "t2", albums)
    #expect(
      try await query(db, "SELECT tag, itunesid, code FROM findings WHERE code LIKE 'album%'")
        == [["t1", "NULL", "albumTitleVariant"]])
  }

  @Test func everySnapshotIsRecordedWithTheDateOfItsTag() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "iTunes-V40-2026-03-01", [track(id: 1)])
    try await write(db, &state, "iTunes-V40-2026-03-01.02", [track(id: 1)])
    try await write(db, &state, "iTunes-V40-2026-03-09", [track(id: 1)])
    try await write(db, &state, "zzz", [track(id: 1)])
    #expect(
      try await query(db, "SELECT tag, date FROM snapshots ORDER BY rowid") == [
        ["iTunes-V40-2026-03-01", "2026-03-01"], ["iTunes-V40-2026-03-01.02", "2026-03-01"],
        ["iTunes-V40-2026-03-09", "2026-03-09"], ["zzz", ""],
      ])
    #expect(
      try await query(
        db, "SELECT substr(date, 1, 4), COUNT(*) FROM snapshots WHERE date != '' GROUP BY 1")
        == [["2026", "3"]])
  }

  @Test func aRefusedSnapshotIsNotRecorded() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "iTunes-V40-2026-03-09", [track(id: 1)])
    var older = state
    let changes = older.apply(snapshot("iTunes-V40-2026-03-01", [track(id: 2)]))
    await #expect(throws: ArchiveWriteError.self) { try await db.writeArchive(changes) }
    #expect(try await query(db, "SELECT tag FROM snapshots") == [["iTunes-V40-2026-03-09"]])
  }

  @Test func sortNameFollowsTheNewestData() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1, sortArtist: "Artist, The")])
    try await write(db, &state, "t2", [track(id: 1, sortArtist: "Artist, A")])
    #expect(try await query(db, "SELECT sortname FROM artists") == [["Artist, A"]])
    #expect(try await query(db, "SELECT COUNT(*) FROM artists") == [["1"]])
  }

  @Test func sharedPlayDatesAreListed() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(
      db, &state, "t1",
      [
        track(id: 1, playCount: 1, playDate: Self.feb3),
        track(id: 2, playCount: 1, playDate: Self.feb3),
        track(id: 3, playCount: 1, playDate: Self.mar1),
      ])
    #expect(try await query(db, "SELECT date, songs FROM sharedplaydates") == [[Self.feb3, "2"]])
    #expect(
      try await query(db, "SELECT itunesid, code FROM findings") == [["2", "sharedPlayDate"]])
  }

  @Test func snapshotThatIsNotNewerIsRefusedAndNothingIsWritten() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t2", [track(id: 1, playCount: 5, playDate: Self.mar1)])
    var older = state
    let changes = older.apply(snapshot("t1", [track(id: 2)]))
    await #expect(throws: ArchiveWriteError.notNewer(tag: "t1", lastTag: "t2")) {
      try await db.writeArchive(changes)
    }
    await #expect(throws: ArchiveWriteError.notNewer(tag: "t2", lastTag: "t2")) {
      try await db.writeArchive(changes.with(tag: "t2"))
    }
    #expect(try await db.archiveLastTag() == "t2")
    #expect(try await query(db, "SELECT itunesid FROM songs") == [["1"]])
  }

  @Test func failureWritesNothing() async throws {
    let db = try await database()
    var state = ArchiveState()
    try await write(db, &state, "t1", [track(id: 1)])
    // A song with no album name fails after the artists have been written.
    var bad = state
    let changes = bad.apply(
      snapshot("t2", [track(id: 2, artist: "Other"), track(id: 3, album: nil)]))
    await #expect(throws: ArchiveWriteError.noAlbumName(persistentID: 3)) {
      try await db.writeArchive(changes)
    }
    #expect(try await db.archiveLastTag() == "t1")
    #expect(try await query(db, "SELECT name FROM artists") == [["Artist"]])
    #expect(try await query(db, "SELECT itunesid FROM songs") == [["1"]])
  }
}

extension SnapshotChanges {
  fileprivate func with(tag: String) -> SnapshotChanges {
    SnapshotChanges(
      tag: tag, songs: songs, plays: plays, successors: successors,
      dateAddedChanges: dateAddedChanges, playStates: playStates,
      musicCounts: musicCounts, added: added,
      released: released, findings: findings, activeOtherFindings: activeOtherFindings,
      partialAttributes: partialAttributes, pending: pending)
  }
}

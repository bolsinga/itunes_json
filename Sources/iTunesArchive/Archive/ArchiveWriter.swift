//
//  ArchiveWriter.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation

#if canImport(os)
  import os
#endif

extension Logger {
  fileprivate static let archiveWriter = Logger(category: "archiveWriter")
}

package enum ArchiveWriteError: Error, Equatable, CustomStringConvertible {
  /// The snapshot is not newer than the last one that was applied.
  case notNewer(tag: String, lastTag: String)
  /// The archive was written by a version of the schema that this one cannot update.
  case schemaVersion(found: String, expected: String)
  case noArtist(persistentID: UInt)
  case noAlbumName(persistentID: UInt)

  package var description: String {
    switch self {
    case .notNewer(let tag, let lastTag): "\(tag) is not newer than the last snapshot, \(lastTag)."
    case .schemaVersion(let found, let expected):
      "The archive has schema version \(found), and this version needs \(expected). Build it again with --clear."
    case .noArtist(let id): "The track \(id) has no artist."
    case .noAlbumName(let id): "The track \(id) has no album name."
    }
  }
}

extension Database {
  /// Turns on foreign keys and creates the tables and views if they are not there. Call it each
  /// time an archive is opened, because the pragma is for one connection.
  package func prepareArchive() throws {
    catalogMirror = nil
    try execute("PRAGMA foreign_keys = ON")
    try transaction { db in
      // An archive of another schema version has other tables, and `CREATE TABLE IF NOT EXISTS`
      // would leave them as they are. It has to be built again.
      let exists = try db.prepare("SELECT 1 FROM sqlite_master WHERE name = 'archivestate'")
      defer { exists.close() }
      if !(try db.run(exists, []).isEmpty),
        let found = try db.readArchiveState("schemaversion"), found != ArchiveSchema.version
      {
        throw ArchiveWriteError.schemaVersion(found: found, expected: ArchiveSchema.version)
      }
      try db.execute(ArchiveSchema.tables)
      try db.execute(ArchiveSchema.views)
      try db.setArchiveState("schemaversion", ArchiveSchema.version)
      try db.setArchiveState("toolversion", iTunesVersion)
    }
  }

  /// The tag of the newest snapshot that was applied. Nil for an archive that is empty.
  package func archiveLastTag() throws -> String? {
    try transaction { db in try db.readArchiveState("lasttag") }
  }

  /// Writes what one snapshot changes, and the tag, in one transaction. A snapshot that is not
  /// newer than the last one is refused. A failure writes nothing.
  ///
  /// The order of tags is the caller's. By default it is the order of the strings, as the old
  /// `archive` has it.
  package func writeArchive(
    _ changes: SnapshotChanges,
    isOrderedBefore: @escaping @Sendable (String, String) -> Bool = {
      $0 < $1
    }
  ) throws {
    let delta = try transaction { db -> CatalogMirror.CatalogDelta in
      let last = try db.readArchiveState("lasttag")
      if let last, !isOrderedBefore(last, changes.tag) {
        throw ArchiveWriteError.notNewer(tag: changes.tag, lastTag: last)
      }
      var delta = try db.writeCatalog(changes, previousTag: last)
      try db.writeTimeline(changes)
      try db.writeFindings(changes.findings)
      // An album or an artist is unused only when a song moved to another one.
      if delta.movedSong {
        let removed = try db.removeUnusedRows(tag: changes.tag)
        delta.removedAlbums = removed.albums
        delta.removedArtists = removed.artists
      }
      try db.writeCarryOver(changes)
      try db.writeSnapshot(changes.tag)
      try db.setArchiveState("lasttag", changes.tag)
      return delta
    }
    // The transaction is committed, so the mirror is what the tables have.
    catalogMirror?.apply(delta)
  }
}

// MARK: - Statements

extension Database {
  package func prepare(_ sql: String) throws -> Database.PreparedStatement {
    try Database.PreparedStatement(string: sql, db: self)
  }

  @discardableResult
  package func run(_ statement: Database.PreparedStatement, _ arguments: [Value]) throws
    -> [Row]
  {
    if !arguments.isEmpty { try statement.bind(arguments: arguments) { errorString } }
    return try statement.execute { errorString }
  }

  /// Records that the snapshot was applied, with the day its tag has: "2025-01-01" for
  /// "iTunes-V40-2025-01-01.02". A tag that is not a structured tag has no day, and is ''.
  fileprivate func writeSnapshot(_ tag: String) throws {
    let date = TagParser().structuredTag(tag).map { String($0.stamp.prefix(10)) } ?? ""
    let statement = try prepare("INSERT INTO snapshots (tag, date) VALUES (?, ?)")
    defer { statement.close() }
    try run(statement, [.string(tag), .string(date)])
  }

  fileprivate func setArchiveState(_ key: String, _ value: String) throws {
    let statement = try prepare(
      "INSERT INTO archivestate (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value"
    )
    defer { statement.close() }
    try run(statement, [.string(key), .string(value)])
  }

  package func readArchiveState(_ key: String) throws -> String? {
    let statement = try prepare("SELECT value FROM archivestate WHERE key = ?")
    defer { statement.close() }
    return try run(statement, [.string(key)]).first?.first?.value.string
  }
}

// MARK: - Catalog

extension Array where Element == String {
  fileprivate var mostCommon: String {
    // Most common first, then alphabetical.
    Dictionary(grouping: self, by: { $0 }).map { ($0.key, $0.value.count) }
      .sorted { ($1.1, $0.0) < ($0.1, $1.0) }.first?.0 ?? ""
  }
}

extension Database {
  /// Sets the artists, albums and songs of the snapshot to what it has, writing the rows that are
  /// new or different from what the tables have (`CatalogMirror`). A song that is not in the
  /// snapshot keeps its row, and is gone (`songsgone`) since the snapshot before.
  ///
  /// New rows are written in the order they always were, so they get the same ids.
  fileprivate func writeCatalog(_ changes: SnapshotChanges, previousTag: String?) throws
    -> CatalogMirror.CatalogDelta
  {
    let mirror = try loadedCatalogMirror()
    var delta = CatalogMirror.CatalogDelta()

    // Artists: the sort name is the one the artist's tracks have. A name that is only the owner of
    // an album takes the sort name of the owner.
    var trackArtistSort = [String: String]()
    var ownerSorts = [String: [String]]()
    for track in changes.songs {
      guard let artist = track.artistName else {
        throw ArchiveWriteError.noArtist(persistentID: track.persistentID)
      }
      trackArtistSort[artist.name] =
        trackArtistSort[artist.name].flatMap { $0.isEmpty ? nil : $0 }
        ?? artist.sorted
      let owner = track.albumOwner.name
      if !owner.sorted.isEmpty { ownerSorts[owner.name, default: []].append(owner.sorted) }
    }
    let names = Set(trackArtistSort.keys).union(
      changes.songs.map { $0.albumOwner.name.name }
    ).sorted()

    let upsertArtist = try prepare(
      "INSERT INTO artists (name, sortname) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET sortname = excluded.sortname"
    )
    let selectArtist = try prepare("SELECT id FROM artists WHERE name = ?")
    defer {
      upsertArtist.close()
      selectArtist.close()
    }
    var artistIDs = [String: Int64]()
    for name in names {
      let sortName =
        trackArtistSort[name].flatMap { $0.isEmpty ? nil : $0 } ?? ownerSorts[name]?.mostCommon
        ?? ""
      if let known = mirror.artists[name], known.sortName == sortName {
        artistIDs[name] = known.id
        continue
      }
      try run(upsertArtist, [.string(name), .string(sortName)])
      guard let id = try run(selectArtist, [.string(name)]).first?.first?.value.integer else {
        throw DatabaseError.cannotStep("no artist \(name)")
      }
      artistIDs[name] = id
      delta.artists[name] = CatalogMirror.ArtistRow(id: id, sortName: sortName)
    }

    // Albums: an album is its identity. The sort name is the one its tracks have.
    var albumSorts = [AlbumIdentity: [String]]()
    for track in changes.songs {
      guard let album = track.album, !album.isEmpty else {
        throw ArchiveWriteError.noAlbumName(persistentID: track.persistentID)
      }
      let sorted = SortableName(name: album, sorted: track.sortAlbum ?? "").sorted
      albumSorts[track.albumIdentity, default: []].append(sorted)
    }
    let upsertAlbum = try prepare(
      """
      INSERT INTO albums (artistid, name, sortname, trackcount, disccount, discnumber, compilation)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(artistid, name, trackcount, disccount, discnumber, compilation)
      DO UPDATE SET sortname = excluded.sortname
      """)
    let selectAlbum = try prepare(
      """
      SELECT id FROM albums WHERE artistid = ? AND name = ? AND trackcount = ? AND disccount = ?
      AND discnumber = ? AND compilation = ?
      """)
    defer {
      upsertAlbum.close()
      selectAlbum.close()
    }
    var albumIDs = [AlbumIdentity: Int64]()
    let identities = albumSorts.keys.sorted {
      ($0.owner, $0.name, $0.discNumber, $0.trackCount, $0.discCount, $0.compilation ? 1 : 0)
        < ($1.owner, $1.name, $1.discNumber, $1.trackCount, $1.discCount, $1.compilation ? 1 : 0)
    }
    for identity in identities {
      let ownerID = artistIDs[identity.owner] ?? 0
      let sortName = (albumSorts[identity] ?? []).filter { !$0.isEmpty }.mostCommon
      let albumKey = CatalogMirror.AlbumKey(
        artistID: ownerID, name: identity.name, trackCount: identity.trackCount,
        discCount: identity.discCount, discNumber: identity.discNumber,
        compilation: identity.compilation)
      if let known = mirror.albums[albumKey], known.sortName == sortName {
        albumIDs[identity] = known.id
        continue
      }
      let key: [Value] = [
        .integer(ownerID), .string(identity.name),
        .integer(Int64(identity.trackCount)), .integer(Int64(identity.discCount)),
        .integer(Int64(identity.discNumber)), .integer(identity.compilation ? 1 : 0),
      ]
      try run(
        upsertAlbum,
        [key[0], key[1], .string(sortName), key[2], key[3], key[4], key[5]])
      guard let id = try run(selectAlbum, key).first?.first?.value.integer else {
        throw DatabaseError.cannotStep("no album \(identity.name)")
      }
      albumIDs[identity] = id
      delta.albums[albumKey] = CatalogMirror.AlbumRow(id: id, sortName: sortName)
    }

    // Songs. A song is written when it is new, when something about it is different, and when it
    // comes back after it was gone.
    let upsertSong = try prepare(
      """
      INSERT INTO songs (itunesid, name, sortname, artistid, albumid, composer, tracknumber, year, duration, comments, genre)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(itunesid) DO UPDATE SET name = excluded.name, sortname = excluded.sortname,
        artistid = excluded.artistid, albumid = excluded.albumid, composer = excluded.composer,
        tracknumber = excluded.tracknumber, year = excluded.year, duration = excluded.duration,
        comments = excluded.comments, genre = excluded.genre
      """)
    let deleteGone = try prepare("DELETE FROM songsgone WHERE itunesid = ?")
    let insertGone = try prepare("INSERT INTO songsgone (itunesid, lastseen) VALUES (?, ?)")
    defer {
      upsertSong.close()
      deleteGone.close()
      insertGone.close()
    }
    var seen = Set<UInt>(minimumCapacity: changes.songs.count)
    for track in changes.songs {
      guard let artist = track.artistName else {
        throw ArchiveWriteError.noArtist(persistentID: track.persistentID)
      }
      let id = track.persistentID
      seen.insert(id)
      let song = track.songName
      let row = CatalogMirror.SongRow(
        name: song.name, sortName: song.sorted, artistID: artistIDs[artist.name] ?? 0,
        albumID: albumIDs[track.albumIdentity] ?? 0, composer: track.songComposer,
        trackNumber: track.trackNumber ?? 0, year: track.year ?? 0, duration: track.totalTime ?? 0,
        comments: track.songComments, genre: track.songGenre)
      let old = delta.songs[id] ?? mirror.songs[id]
      let wasGone = mirror.gone.contains(id)
      if let old, old == row, !wasGone { continue }
      if let old, old.artistID != row.artistID || old.albumID != row.albumID {
        delta.movedSong = true
      }
      try run(
        upsertSong,
        [
          .string(track.songPersistentID), .string(row.name), .string(row.sortName),
          .integer(row.artistID), .integer(row.albumID), .string(row.composer),
          .integer(Int64(row.trackNumber)), .integer(Int64(row.year)),
          .integer(Int64(row.duration)), .string(row.comments), .string(row.genre),
        ])
      delta.songs[id] = row
      if wasGone {
        try run(deleteGone, [.string(track.songPersistentID)])
        delta.returned.append(id)
      }
    }

    // A song that was in the snapshot before and is not in this one was last seen then.
    if let previousTag {
      let leavers = mirror.songs.keys.filter { !seen.contains($0) && !mirror.gone.contains($0) }
        .sorted()
      for id in leavers {
        try run(insertGone, [.string(String(id)), .string(previousTag)])
      }
      delta.left = leavers
    }
    return delta
  }
}

// MARK: - Timeline

extension Database {
  fileprivate func writeTimeline(_ changes: SnapshotChanges) throws {
    let insertAdded = try prepare(
      "INSERT INTO added (itunesid, date) VALUES (?, ?) ON CONFLICT(itunesid) DO UPDATE SET date = excluded.date"
    )
    let insertReleased = try prepare(
      "INSERT OR IGNORE INTO released (itunesid, date) VALUES (?, ?)")
    let insertPlay = try prepare(
      "INSERT INTO plays (itunesid, date, delta, count, tag) VALUES (?, ?, ?, ?, ?)")
    let upsertState = try prepare(
      "INSERT INTO playstate (itunesid, seencount, seendate) VALUES (?, ?, ?) ON CONFLICT(itunesid) DO UPDATE SET seencount = excluded.seencount, seendate = excluded.seendate"
    )
    let updateMusicCount = try prepare("UPDATE playstate SET musiccount = ? WHERE itunesid = ?")
    let insertDateAddedChange = try prepare(
      """
      INSERT INTO dateaddedchanges
        (tag, itunesid, kept, previous, now, shift, hours, residual, datemodified, kind, tracktype, adopted)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      """)
    let insertSuccessor = try prepare(
      "INSERT INTO successors (itunesid, successor, tag, carried) VALUES (?, ?, ?, ?)")
    defer {
      insertDateAddedChange.close()
      insertSuccessor.close()
      insertAdded.close()
      insertReleased.close()
      insertPlay.close()
      upsertState.close()
      updateMusicCount.close()
    }
    for row in changes.added {
      try run(insertAdded, [.string(String(row.persistentID)), .string(row.date)])
    }
    for row in changes.released {
      try run(insertReleased, [.string(String(row.persistentID)), .string(row.date)])
    }
    for play in changes.plays {
      try run(
        insertPlay,
        [
          .string(String(play.persistentID)), .string(play.date), .integer(Int64(play.delta)),
          .integer(Int64(play.count)), .string(play.tag),
        ])
    }
    for row in changes.dateAddedChanges {
      try run(
        insertDateAddedChange,
        [
          .string(row.tag), .string(String(row.persistentID)), .string(row.kept),
          .string(row.previous), .string(row.now), .integer(Int64(row.shift)),
          .integer(Int64(row.hours)), .integer(Int64(row.residual)), .string(row.dateModified),
          .string(row.kind), .string(row.trackType), .integer(row.adopted ? 1 : 0),
        ])
    }
    for row in changes.successors {
      try run(
        insertSuccessor,
        [
          .string(String(row.persistentID)), .string(String(row.successor)), .string(row.tag),
          .integer(Int64(row.carried)),
        ])
    }
    for (id, state) in changes.playStates.sorted(by: { $0.key < $1.key }) {
      try run(
        upsertState,
        [.string(String(id)), .integer(Int64(state.seenCount)), .string(state.seenDate)])
    }
    // The row is there, because a song with a count has a state.
    for (id, count) in changes.musicCounts.sorted(by: { $0.key < $1.key }) {
      try run(updateMusicCount, [.integer(Int64(count)), .string(String(id))])
    }
  }
}

// MARK: - Findings

extension Database {
  fileprivate func writeFindings(_ findings: [FindingRecord]) throws {
    let insert = try prepare(
      "INSERT INTO findings (tag, itunesid, code, detail) VALUES (?, ?, ?, ?)")
    defer { insert.close() }
    for finding in findings {
      try run(
        insert,
        [
          .string(finding.tag), finding.persistentID.map { .string(String($0)) } ?? .null,
          .string(finding.code), .string(finding.detail),
        ])
      Logger.archiveWriter.info(
        "\(finding.tag, privacy: .public) \(finding.persistentID.map(String.init) ?? "-", privacy: .public) \(finding.code, privacy: .public) \(finding.detail, privacy: .public)"
      )
    }
  }

  /// Deletes an album that no song refers to, and then an artist that no song or album refers to.
  /// Each is written as a finding with the whole row first.
  @discardableResult
  fileprivate func removeUnusedRows(tag: String) throws -> (albums: [Int64], artists: [Int64]) {
    let albums = try prepare(
      """
      SELECT al.id, ar.name, al.name, al.sortname, al.trackcount, al.disccount, al.discnumber, al.compilation
      FROM albums al JOIN artists ar ON ar.id = al.artistid
      WHERE al.id NOT IN (SELECT albumid FROM songs) ORDER BY al.id
      """)
    let deleteAlbum = try prepare("DELETE FROM albums WHERE id = ?")
    let artists = try prepare(
      """
      SELECT id, name, sortname FROM artists
      WHERE id NOT IN (SELECT artistid FROM songs) AND id NOT IN (SELECT artistid FROM albums)
      ORDER BY id
      """)
    let deleteArtist = try prepare("DELETE FROM artists WHERE id = ?")
    defer {
      albums.close()
      deleteAlbum.close()
      artists.close()
      deleteArtist.close()
    }

    var removals = [FindingRecord]()
    var removedAlbums = [Int64]()
    var removedArtists = [Int64]()
    for row in try run(albums, []) {
      let values = row.map(\.value)
      guard let id = values[0].integer else { continue }
      removals.append(
        FindingRecord(
          tag: tag, persistentID: nil, code: "albumRemoved",
          detail:
            "owner=\"\(values[1])\" name=\"\(values[2])\" sortname=\"\(values[3])\" trackcount=\(values[4]) disccount=\(values[5]) discnumber=\(values[6]) compilation=\(values[7])"
        ))
      try run(deleteAlbum, [.integer(id)])
      removedAlbums.append(id)
    }
    for row in try run(artists, []) {
      let values = row.map(\.value)
      guard let id = values[0].integer else { continue }
      removals.append(
        FindingRecord(
          tag: tag, persistentID: nil, code: "artistRemoved",
          detail: "name=\"\(values[1])\" sortname=\"\(values[2])\""))
      try run(deleteArtist, [.integer(id)])
      removedArtists.append(id)
    }
    try writeFindings(removals)
    return (removedAlbums, removedArtists)
  }
}

// MARK: - Carry over

extension ArchiveState {
  /// The keys of `archivestate` that hold what an update needs and the tables do not have.
  package static let activeFindingsKey = "activefindings"
  package static let partialAttributesKey = "partialattributes"
  package static let pendingKey = "pendingtracks"
}

extension Database {
  /// Keeps the findings that the next snapshot has to compare with, and the required numbers of
  /// the songs that have no row. See `loadArchiveState()`.
  fileprivate func writeCarryOver(_ changes: SnapshotChanges) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try setArchiveState(
      ArchiveState.activeFindingsKey,
      try encoder.encode(changes.activeOtherFindings).asUTF8String())
    try setArchiveState(
      ArchiveState.partialAttributesKey,
      try encoder.encode(
        Dictionary(
          uniqueKeysWithValues: changes.partialAttributes.map { (String($0.key), $0.value) })
      ).asUTF8String())
    try setArchiveState(
      ArchiveState.pendingKey,
      try encoder.encode(
        Dictionary(uniqueKeysWithValues: changes.pending.map { (String($0.key), $0.value) })
      ).asUTF8String())
  }
}

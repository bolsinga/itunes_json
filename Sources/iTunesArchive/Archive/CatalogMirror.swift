//
//  CatalogMirror.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation

/// What `artists`, `albums`, `songs` and `songsgone` have, kept in memory by the `Database` that
/// writes the archive, so that a snapshot only writes the rows that are new or different. Almost
/// nothing changes from one snapshot to the next, and writing every row each time was the longest
/// part of building an archive.
///
/// It is read from the tables the first time it is needed, so an update and a rebuild start from
/// what the database has. A transaction makes a `CatalogDelta` of what it wrote, and the delta is
/// applied after the transaction commits, so a transaction that is rolled back leaves the mirror as
/// it was. Only one `Database` writes a file at a time (`ArchiveEngine` holds a lock).
package struct CatalogMirror: Sendable {
  package struct ArtistRow: Equatable, Sendable {
    let id: Int64
    let sortName: String
  }

  /// The identity of an album row.
  package struct AlbumKey: Hashable, Sendable {
    let artistID: Int64
    let name: String
    let trackCount: Int
    let discCount: Int
    let discNumber: Int
    let compilation: Bool
  }

  package struct AlbumRow: Equatable, Sendable {
    let id: Int64
    let sortName: String
  }

  /// Every column of a row of `songs` that a snapshot sets.
  package struct SongRow: Equatable, Sendable {
    let name: String
    let sortName: String
    let artistID: Int64
    let albumID: Int64
    let composer: String
    let trackNumber: Int
    let year: Int
    let duration: Int
    let comments: String
    let genre: String
  }

  var artists = [String: ArtistRow]()
  var albums = [AlbumKey: AlbumRow]()
  var songs = [UInt: SongRow]()
  /// The songs that have a row in `songsgone`: they are not in the newest snapshot.
  var gone = Set<UInt>()

  /// What a transaction wrote, to apply to the mirror once it has committed.
  package struct CatalogDelta: Sendable {
    var artists = [String: ArtistRow]()
    var albums = [AlbumKey: AlbumRow]()
    var songs = [UInt: SongRow]()
    /// Songs that were gone and are in the snapshot.
    var returned = [UInt]()
    /// Songs that were in the snapshot before and are not in this one.
    var left = [UInt]()
    /// A song that has a row has another artist or album, so one of the old ones can be unused.
    var movedSong = false
    var removedAlbums = [Int64]()
    var removedArtists = [Int64]()
  }

  mutating func apply(_ delta: CatalogDelta) {
    for (name, row) in delta.artists { artists[name] = row }
    for (key, row) in delta.albums { albums[key] = row }
    for (id, row) in delta.songs { songs[id] = row }
    for id in delta.returned { gone.remove(id) }
    for id in delta.left { gone.insert(id) }
    if !delta.removedAlbums.isEmpty {
      let removed = Set(delta.removedAlbums)
      albums = albums.filter { !removed.contains($0.value.id) }
    }
    if !delta.removedArtists.isEmpty {
      let removed = Set(delta.removedArtists)
      artists = artists.filter { !removed.contains($0.value.id) }
    }
  }
}

extension Database {
  /// The mirror, read from the tables if this is the first time.
  package func loadedCatalogMirror() throws -> CatalogMirror {
    if let catalogMirror { return catalogMirror }
    var mirror = CatalogMirror()
    for row in try rows("SELECT id, name, sortname FROM artists") {
      guard let id = row[0].integer, let name = row[1].string, let sortName = row[2].string else {
        throw DatabaseError.cannotStep("an artist that cannot be read")
      }
      mirror.artists[name] = CatalogMirror.ArtistRow(id: id, sortName: sortName)
    }
    for row in try rows(
      """
      SELECT id, artistid, name, sortname, trackcount, disccount, discnumber, compilation
      FROM albums
      """)
    {
      guard let id = row[0].integer, let artistID = row[1].integer, let name = row[2].string,
        let sortName = row[3].string, let trackCount = row[4].integer,
        let discCount = row[5].integer, let discNumber = row[6].integer,
        let compilation = row[7].integer
      else { throw DatabaseError.cannotStep("an album that cannot be read") }
      mirror.albums[
        CatalogMirror.AlbumKey(
          artistID: artistID, name: name, trackCount: Int(trackCount), discCount: Int(discCount),
          discNumber: Int(discNumber), compilation: compilation == 1)] =
        CatalogMirror.AlbumRow(id: id, sortName: sortName)
    }
    for row in try rows(
      """
      SELECT itunesid, name, sortname, artistid, albumid, composer, tracknumber, year, duration,
        comments, genre
      FROM songs
      """)
    {
      guard let id = row[0].persistentID, let name = row[1].string, let sortName = row[2].string,
        let artistID = row[3].integer, let albumID = row[4].integer, let composer = row[5].string,
        let trackNumber = row[6].integer, let year = row[7].integer,
        let duration = row[8].integer, let comments = row[9].string, let genre = row[10].string
      else { throw DatabaseError.cannotStep("a song that cannot be read") }
      mirror.songs[id] = CatalogMirror.SongRow(
        name: name, sortName: sortName, artistID: artistID, albumID: albumID, composer: composer,
        trackNumber: Int(trackNumber), year: Int(year), duration: Int(duration),
        comments: comments, genre: genre)
    }
    for row in try rows("SELECT itunesid FROM songsgone") {
      guard let id = row[0].persistentID else {
        throw DatabaseError.cannotStep("a gone song that cannot be read")
      }
      mirror.gone.insert(id)
    }
    catalogMirror = mirror
    return mirror
  }
}

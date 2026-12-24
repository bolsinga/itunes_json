//
//  ListeningHistoryNames.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The albums and the artists of a history, numbered from 0, from the rows of the archive's
/// `albums` and `artists` tables. The plays and the additions read them the same way.
struct ListeningHistoryNames: Sendable {
  /// The statements that read them, in the order that `init` takes their rows.
  static let statements: [(sql: String, arguments: [String: Database.Value])] = [
    (
      "SELECT id, name, artistid, compilation, disccount, discnumber, trackcount FROM albums ORDER BY id",
      [:]
    ),
    ("SELECT id, name FROM artists ORDER BY id", [:]),
  ]

  private struct AlbumKey: Hashable {
    let owner: Int
    let name: String
    let compilation: Bool
    let discCount: Int
    let trackCount: Int
  }

  /// The index of an artist of the history, by the id of the archive.
  let artistIndices: [Int: Int]
  /// The index of an album of the history, by the id of the archive.
  let albumIndices: [Int: Int]
  let albums: [ListeningHistory.Album]
  let artists: [String]

  init(albumRows: [Database.Row], artistRows: [Database.Row]) throws {
    var artistIndices = [Int: Int](minimumCapacity: artistRows.count)
    var artists = [String]()
    artists.reserveCapacity(artistRows.count)
    for row in artistRows {
      artistIndices[try row.int("id")] = artists.count
      artists.append(try row.string("name"))
    }

    // The discs of an album are one album. The archive has a row for each disc (RFC 0005), and the
    // history has one for the album: its owner, its name, its number of discs and its compilation
    // flag, which are the same for every disc. A track count is of a disc, so it only tells
    // albums apart when there is one disc.
    var albumIndices = [Int: Int](minimumCapacity: albumRows.count)
    var albumKeys = [AlbumKey: Int]()
    var albums = [ListeningHistory.Album]()
    albums.reserveCapacity(albumRows.count)
    // The tracks of each disc of each album. A disc can have more than one row when its track
    // count changed, so it has the most of them.
    var discTracks = [Int: [Int: Int]]()
    for row in albumRows {
      let owner = artistIndices[try row.int("artistid")] ?? 0
      let name = try row.string("name")
      let compilation = try row.int("compilation") == 1
      let discCount = try row.int("disccount")
      let key = AlbumKey(
        owner: owner, name: name, compilation: compilation, discCount: discCount,
        trackCount: discCount > 1 ? 0 : try row.int("trackcount"))
      let index: Int
      if let found = albumKeys[key] {
        index = found
      } else {
        index = albums.count
        albumKeys[key] = index
        albums.append(ListeningHistory.Album(name: name, owner: owner, compilation: compilation))
      }
      albumIndices[try row.int("id")] = index
      let disc = try row.int("discnumber")
      let tracks = try row.int("trackcount")
      discTracks[index, default: [:]][disc] = max(discTracks[index]?[disc] ?? 0, tracks)
    }
    for (index, discs) in discTracks {
      albums[index].trackCount = discs.values.reduce(0, +)
    }
    self.artistIndices = artistIndices
    self.albumIndices = albumIndices
    self.albums = albums
    self.artists = artists
  }
}

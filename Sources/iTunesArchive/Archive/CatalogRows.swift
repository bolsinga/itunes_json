//
//  CatalogRows.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// The artists, albums and songs that a snapshot sets in the catalog, with everything about them
/// that the tracks have, and none of what the database has (the ids). `writeCatalog` needs them
/// for every snapshot, and almost all of them are the same as the ones before, so what it does is
/// to look each up in the mirror. Working them out, which is the identity of every track, the
/// names, and the sort names that the tracks have, took longer than writing the catalog, and
/// they are a function of the tracks alone, so a snapshot's are worked out before it is its turn
/// to be written.
///
/// An artist, an album or a song is found by its index in `artists`, `albums` or `songs`.
package struct CatalogRows: Sendable, Equatable {
  /// A name that a track has as its artist or as the owner of its album.
  package struct Artist: Sendable, Equatable {
    package let name: String
    package let sortName: String
  }

  package struct Album: Sendable, Equatable {
    package let identity: AlbumIdentity
    /// The index of the owner in `artists`.
    package let ownerIndex: Int
    package let sortName: String
  }

  package struct Song: Sendable, Equatable {
    package let persistentID: UInt
    /// The index of the artist of the track in `artists`, and of its album in `albums`.
    package let artistIndex: Int
    package let albumIndex: Int
    package let name: String
    package let sortName: String
    package let composer: String
    package let trackNumber: Int
    package let year: Int
    package let duration: Int
    package let comments: String
    package let genre: String
  }

  /// The artists, in the order that they are written: by name.
  package let artists: [Artist]
  /// The albums, in the order that they are written: by owner, name, disc number, track count, disc
  /// count and compilation flag.
  package let albums: [Album]
  /// The songs, in the order of the tracks.
  package let songs: [Song]
  /// The first track that has no artist, which the write has to say. When there is one, there are
  /// no `artists`, `albums` or `songs`.
  package let firstWithoutArtist: UInt?
  /// The first track whose album has no name, which the write has to say. When there is one, there
  /// are no `albums` or `songs`, and the `artists` are those of the tracks.
  package let firstWithoutAlbumName: UInt?

  package init(tracks: [Track]) {
    // Artists: the sort name is the one the artist's tracks have. A name that is only the owner of
    // an album takes the sort name of the owner.
    let soleArtists = SoleArtistCompilations(tracks)
    var trackArtistSort = [String: String]()
    var ownerSorts = [String: [String]]()
    var ownerNames = Set<String>()
    for track in tracks {
      guard let artist = track.artistName else {
        self.artists = []
        self.albums = []
        self.songs = []
        self.firstWithoutArtist = track.persistentID
        self.firstWithoutAlbumName = nil
        return
      }
      trackArtistSort[artist.name] =
        trackArtistSort[artist.name].flatMap { $0.isEmpty ? nil : $0 }
        ?? artist.sorted
      let owner = track.albumOwner(soleArtists).name
      ownerNames.insert(owner.name)
      if !owner.sorted.isEmpty { ownerSorts[owner.name, default: []].append(owner.sorted) }
    }
    let names = Set(trackArtistSort.keys).union(ownerNames).sorted()
    var artistIndices = [String: Int](minimumCapacity: names.count)
    var artists = [Artist]()
    artists.reserveCapacity(names.count)
    for name in names {
      let sortName =
        trackArtistSort[name].flatMap { $0.isEmpty ? nil : $0 } ?? ownerSorts[name]?.mostCommon
        ?? ""
      artistIndices[name] = artists.count
      artists.append(Artist(name: name, sortName: sortName))
    }
    self.artists = artists
    self.firstWithoutArtist = nil

    // Albums: an album is its identity. The sort name is the one its tracks have.
    var albumSorts = [AlbumIdentity: [String]]()
    var identities = [AlbumIdentity]()
    identities.reserveCapacity(tracks.count)
    for track in tracks {
      guard let album = track.album, !album.isEmpty else {
        self.albums = []
        self.songs = []
        self.firstWithoutAlbumName = track.persistentID
        return
      }
      let sorted = SortableName(name: album, sorted: track.sortAlbum ?? "").sorted
      let identity = track.albumIdentity(soleArtists)
      identities.append(identity)
      albumSorts[identity, default: []].append(sorted)
    }
    self.firstWithoutAlbumName = nil
    let ordered = albumSorts.keys.sorted {
      ($0.owner, $0.name, $0.discNumber, $0.trackCount, $0.discCount, $0.compilation ? 1 : 0)
        < ($1.owner, $1.name, $1.discNumber, $1.trackCount, $1.discCount, $1.compilation ? 1 : 0)
    }
    var albumIndices = [AlbumIdentity: Int](minimumCapacity: ordered.count)
    var albums = [Album]()
    albums.reserveCapacity(ordered.count)
    for identity in ordered {
      albumIndices[identity] = albums.count
      albums.append(
        Album(
          identity: identity, ownerIndex: artistIndices[identity.owner] ?? 0,
          sortName: (albumSorts[identity] ?? []).filter { !$0.isEmpty }.mostCommon))
    }
    self.albums = albums

    // Songs.
    var songs = [Song]()
    songs.reserveCapacity(tracks.count)
    for (track, identity) in zip(tracks, identities) {
      let song = track.songName
      songs.append(
        Song(
          persistentID: track.persistentID,
          artistIndex: track.artistName.flatMap { artistIndices[$0.name] } ?? 0,
          albumIndex: albumIndices[identity] ?? 0, name: song.name, sortName: song.sorted,
          composer: track.songComposer, trackNumber: track.trackNumber ?? 0,
          year: track.year ?? 0, duration: track.totalTime ?? 0, comments: track.songComments,
          genre: track.songGenre))
    }
    self.songs = songs
  }
}

extension Array where Element == String {
  /// The one that is most common, and then the first alphabetically. An empty array has "".
  var mostCommon: String {
    Dictionary(grouping: self, by: { $0 }).map { ($0.key, $0.value.count) }
      .sorted { ($1.1, $0.0) < ($0.1, $1.0) }.first?.0 ?? ""
  }
}

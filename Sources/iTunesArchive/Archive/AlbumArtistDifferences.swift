//
//  AlbumArtistDifferences.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// An album whose album artist is not the artist of its songs. It is for the report of what to fix
/// in Music, and is not a finding that the archive writes.
package struct AlbumArtistDifference: Equatable, Sendable {
  package enum Reason: String, Sendable {
    /// Every song has one artist, and it is not the album artist: the same people spelled in
    /// another way, or a guest named on every song.
    case songsHaveAnotherArtist
    /// The songs have more than one artist, and the album is not owned by `Various Artists`: a
    /// guest on some of the songs, or the same artist spelled in more than one way.
    case songsHaveSeveralArtists
  }

  package let album: String
  package let discNumber: Int
  package let albumArtist: String
  package let reason: Reason
  /// The artists of the songs, by name.
  package let songArtists: [String]
  package let tracks: Int

  package var detail: String {
    let shown = songArtists.prefix(5).joined(separator: " | ")
    let more = songArtists.count > 5 ? " | and \(songArtists.count - 5) more" : ""
    return
      "album=\(album) discNumber=\(discNumber) albumArtist=\(albumArtist) reason=\(reason.rawValue) songArtists=\(songArtists.count) tracks=\(tracks) artists=\(shown)\(more)"
  }
}

extension AlbumIndex {
  /// The album rows that are not owned by `Various Artists` and whose songs are not all by the
  /// album artist, in the order of the other album findings. An album owned by `Various Artists`
  /// is for the compilation flag finding.
  package var albumArtistDifferences: [AlbumArtistDifference] {
    albums.filter { $0.identity.owner != variousArtistsName }
      .sorted {
        let lhs = $0.identity
        let rhs = $1.identity
        return (lhs.owner, lhs.name, lhs.discNumber, lhs.trackCount, lhs.discCount)
          < (rhs.owner, rhs.name, rhs.discNumber, rhs.trackCount, rhs.discCount)
      }
      .compactMap { album in
        let identity = album.identity
        let artists = Set(album.trackIndices.map { tracks[$0].artistName?.name ?? "" })
        guard artists != [identity.owner] else { return nil }
        return AlbumArtistDifference(
          album: identity.name, discNumber: identity.discNumber, albumArtist: identity.owner,
          reason: artists.count == 1 ? .songsHaveAnotherArtist : .songsHaveSeveralArtists,
          songArtists: artists.sorted(), tracks: album.trackIndices.count)
      }
  }
}

extension Array where Element == Track {
  /// See `AlbumIndex.albumArtistDifferences`.
  package var albumArtistDifferences: [AlbumArtistDifference] {
    AlbumIndex(self).albumArtistDifferences
  }
}

//
//  TrackNumbers.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

private struct NumberedAlbumKey: Hashable {
  let album: AlbumIdentity
  let trackNumber: Int
}

extension Array where Element == Track {
  /// One finding for each album row and track number that has songs with different names. One of
  /// them has the wrong number, which Music has to fix. Songs with the same name are the same
  /// track under more than one persistent ID, which is not this problem (see RFC 0005, "A track
  /// that is more than one song").
  package var duplicateTrackNumberFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self) {
      NumberedAlbumKey(album: $0.albumIdentity, trackNumber: $0.trackNumber ?? 0)
    }
    return groups.keys.sorted {
      (
        $0.album.owner, $0.album.name, $0.album.discNumber, $0.album.trackCount,
        $0.album.discCount * 2 + ($0.album.compilation ? 1 : 0), $0.trackNumber
      )
        < (
          $1.album.owner, $1.album.name, $1.album.discNumber, $1.album.trackCount,
          $1.album.discCount * 2 + ($1.album.compilation ? 1 : 0), $1.trackNumber
        )
    }
    .compactMap { key in
      let tracks = (groups[key] ?? []).sorted { $0.persistentID < $1.persistentID }
      guard Set(tracks.map(\.name)).count > 1 else { return nil }
      let songs = tracks.map { "\"\($0.name)\" [\($0.persistentID)]" }.joined(separator: ", ")
      return AlbumFinding(
        persistentID: nil, code: .duplicateTrackNumber,
        detail:
          "album=\(key.album.name) discNumber=\(key.album.discNumber) trackNumber=\(key.trackNumber) songs=\(songs)",
        related: tracks.map(\.persistentID))
    }
  }
}

//
//  CompilationFlag.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension Array where Element == Track {
  /// One finding for each album row whose compilation flag and owner disagree. It is a compilation
  /// that Music does not flag when `Various Artists` owns the album and it has no flag. It is a
  /// flag with one artist on the album when it has the flag and all its songs have one artist.
  ///
  /// Like `albumSplit`, it only logs: whether the flag or the owner is wrong is for Music to fix.
  package var compilationFlagFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self, by: \.albumIdentity)
    return groups.keys.sorted {
      ($0.owner, $0.name, $0.discNumber, $0.trackCount, $0.discCount, $0.compilation ? 1 : 0)
        < ($1.owner, $1.name, $1.discNumber, $1.trackCount, $1.discCount, $1.compilation ? 1 : 0)
    }
    .compactMap { identity in
      let tracks = groups[identity] ?? []
      let artists = Set(tracks.map { $0.artistName?.name ?? "" })
      let reason: String
      if identity.owner == variousArtistsName && !identity.compilation {
        reason = "variousArtistsNotCompilation"
      } else if identity.compilation && artists.count == 1 {
        reason = "compilationWithOneArtist"
      } else {
        return nil
      }
      return AlbumFinding(
        persistentID: nil, code: .compilationFlagMismatch,
        detail:
          "album=\(identity.name) discNumber=\(identity.discNumber) owner=\(identity.owner) compilation=\(identity.compilation) reason=\(reason) songArtists=\(artists.count) tracks=\(tracks.count)"
      )
    }
  }
}

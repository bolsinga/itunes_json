//
//  CompilationFlag.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension AlbumIndex {
  /// One finding for each album row whose compilation flag and owner disagree. It is a compilation
  /// that Music does not flag when `Various Artists` owns the album and it has no flag. It is a
  /// flag with one artist on the album when it has the flag and all its songs have one artist.
  ///
  /// Like `albumSplit`, it only logs: whether the flag or the owner is wrong is for Music to fix.
  package var compilationFlagFindings: [AlbumFinding] {
    // An album that has neither of the two things cannot have a finding, and its artists are not
    // looked at.
    albums.filter { $0.identity.compilation || $0.identity.owner == variousArtistsName }
      .sorted {
        let lhs = $0.identity
        let rhs = $1.identity
        return (
          lhs.owner, lhs.name, lhs.discNumber, lhs.trackCount, lhs.discCount,
          lhs.compilation ? 1 : 0
        )
          < (
            rhs.owner, rhs.name, rhs.discNumber, rhs.trackCount, rhs.discCount,
            rhs.compilation ? 1 : 0
          )
      }
      .compactMap { album in
        let identity = album.identity
        let artists = Set(album.trackIndices.map { tracks[$0].artistName?.name ?? "" })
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
            "album=\(identity.name) discNumber=\(identity.discNumber) owner=\(identity.owner) compilation=\(identity.compilation) reason=\(reason) songArtists=\(artists.count) tracks=\(album.trackIndices.count)"
        )
      }
  }
}

extension Array where Element == Track {
  /// One finding for each album row whose compilation flag and owner disagree. It is a compilation
  /// that Music does not flag when `Various Artists` owns the album and it has no flag. It is a
  /// flag with one artist on the album when it has the flag and all its songs have one artist.
  ///
  /// Like `albumSplit`, it only logs: whether the flag or the owner is wrong is for Music to fix.
  package var compilationFlagFindings: [AlbumFinding] {
    AlbumIndex(self).compilationFlagFindings
  }
}

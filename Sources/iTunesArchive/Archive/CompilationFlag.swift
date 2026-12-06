//
//  CompilationFlag.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension AlbumIndex {
  /// One finding for each album row that `Various Artists` owns and that has no compilation flag.
  /// A flag on an album of one artist is not a finding: it is how Music marks a collection, such
  /// as a greatest hits.
  ///
  /// Like `albumSplit`, it only logs: whether the flag or the owner is wrong is for Music to fix.
  package var compilationFlagFindings: [AlbumFinding] {
    albums.filter { !$0.identity.compilation && $0.identity.owner == variousArtistsName }
      .sorted {
        let lhs = $0.identity
        let rhs = $1.identity
        return (lhs.name, lhs.discNumber, lhs.trackCount, lhs.discCount)
          < (rhs.name, rhs.discNumber, rhs.trackCount, rhs.discCount)
      }
      .map { album in
        let identity = album.identity
        let artists = Set(album.trackIndices.map { tracks[$0].artistName?.name ?? "" })
        return AlbumFinding(
          persistentID: nil, code: .compilationFlagMismatch,
          detail:
            "album=\(identity.name) discNumber=\(identity.discNumber) owner=\(identity.owner) compilation=\(identity.compilation) reason=variousArtistsNotCompilation songArtists=\(artists.count) tracks=\(album.trackIndices.count)"
        )
      }
  }
}

extension Array where Element == Track {
  /// See `AlbumIndex.compilationFlagFindings`.
  package var compilationFlagFindings: [AlbumFinding] {
    AlbumIndex(self).compilationFlagFindings
  }
}

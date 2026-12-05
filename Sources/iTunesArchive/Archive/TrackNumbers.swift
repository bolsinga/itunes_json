//
//  TrackNumbers.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension AlbumIndex {
  /// One finding for each album row and track number that has songs with different names. One of
  /// them has the wrong number, which Music has to fix. Songs with the same name are the same
  /// track under more than one persistent ID, which is not this problem (see RFC 0005, "A track
  /// that is more than one song").
  package var duplicateTrackNumberFindings: [AlbumFinding] {
    // The tracks of each album that have a number that another track of the album has.
    var found = [(album: Int, trackNumber: Int, trackIndices: [Int])]()
    for (index, album) in albums.enumerated() where album.trackIndices.count > 1 {
      var byNumber = [Int: [Int]]()
      for trackIndex in album.trackIndices {
        byNumber[tracks[trackIndex].trackNumber ?? 0, default: []].append(trackIndex)
      }
      for (number, trackIndices) in byNumber where trackIndices.count > 1 {
        found.append((index, number, trackIndices))
      }
    }
    return found.sorted {
      let lhs = albums[$0.album].identity
      let rhs = albums[$1.album].identity
      return (
        lhs.owner, lhs.name, lhs.discNumber, lhs.trackCount,
        lhs.discCount * 2 + (lhs.compilation ? 1 : 0), $0.trackNumber
      )
        < (
          rhs.owner, rhs.name, rhs.discNumber, rhs.trackCount,
          rhs.discCount * 2 + (rhs.compilation ? 1 : 0), $1.trackNumber
        )
    }
    .compactMap { group in
      let named = group.trackIndices.map { tracks[$0] }.sorted { $0.persistentID < $1.persistentID }
      guard Set(named.map(\.name)).count > 1 else { return nil }
      let identity = albums[group.album].identity
      let songs = named.map { "\"\($0.name)\" [\($0.persistentID)]" }.joined(separator: ", ")
      return AlbumFinding(
        persistentID: nil, code: .duplicateTrackNumber,
        detail:
          "album=\(identity.name) discNumber=\(identity.discNumber) trackNumber=\(group.trackNumber) songs=\(songs)",
        related: named.map(\.persistentID))
    }
  }
}

extension Array where Element == Track {
  /// One finding for each album row and track number that has songs with different names. One of
  /// them has the wrong number, which Music has to fix. Songs with the same name are the same
  /// track under more than one persistent ID, which is not this problem (see RFC 0005, "A track
  /// that is more than one song").
  package var duplicateTrackNumberFindings: [AlbumFinding] {
    AlbumIndex(self).duplicateTrackNumberFindings
  }
}

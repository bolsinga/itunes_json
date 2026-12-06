//
//  AlbumOwner.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// The reserved artist that owns a compilation that has no Album Artist.
package let variousArtistsName = "Various Artists"

/// The artist an album belongs to. See RFC 0005, "Catalog rules".
package struct AlbumOwner: Hashable, Sendable {
  package let name: SortableName
}

extension Track {
  /// In order: the non-empty Album Artist, `Various Artists` for a compilation, the track's artist.
  package var albumOwner: AlbumOwner {
    if let albumArtist, !albumArtist.isEmpty {
      return AlbumOwner(name: SortableName(name: albumArtist, sorted: sortAlbumArtist ?? ""))
    }
    if albumIsCompilation == 1 {
      return AlbumOwner(name: SortableName(name: variousArtistsName))
    }
    return AlbumOwner(name: artistName ?? SortableName())
  }

  /// The name of `albumOwner`, without making the `SortableName` that has it.
  fileprivate var albumOwnerName: String {
    if let albumArtist, !albumArtist.isEmpty { return albumArtist }
    if albumIsCompilation == 1 { return variousArtistsName }
    return (artist ?? albumArtist ?? nil) ?? ""
  }

  package var albumIdentity: AlbumIdentity {
    AlbumIdentity(
      owner: albumOwnerName, name: album ?? "", trackCount: trackCount.positive ?? 0,
      discCount: albumDiscCount, discNumber: albumDiscNumber, compilation: albumIsCompilation == 1)
  }
}

/// One album row: each disc is its own album.
package struct AlbumIdentity: Hashable, Sendable {
  package let owner: String
  package let name: String
  package let trackCount: Int
  package let discCount: Int
  package let discNumber: Int
  package let compilation: Bool
}

package enum AlbumFindingCode: String, Sendable {
  case albumSplit
  case duplicateTrackNumber
  case compilationFlagMismatch
  case discNameMismatch
  case albumTitleVariant
}

package struct AlbumFinding: Equatable, Sendable {
  package let persistentID: UInt?
  package let code: AlbumFindingCode
  package let detail: String
  /// The tracks that the finding is about besides `persistentID`. For a split album, the tracks
  /// that are not in the most common variant.
  package var related: [UInt] = []
}

package enum AlbumSplitReason: String, Comparable, Sendable {
  case sameOwnerDiffers
  case compilationOwnersDiffer

  package static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

private struct AlbumGroupKey: Hashable {
  let name: String
  let discNumber: Int
}

extension AlbumIdentity {
  fileprivate var sortKey: [String] {
    [owner, String(trackCount), String(discCount), String(compilation)]
  }
}

extension AlbumIndex {
  /// One finding for each album name and disc number that would become more than one album row
  /// for a reason in `AlbumSplitReason`.
  package var albumSplitFindings: [AlbumFinding] {
    var groups = [AlbumGroupKey: [Int]]()
    for (index, album) in albums.enumerated() {
      groups[
        AlbumGroupKey(name: album.identity.name, discNumber: album.identity.discNumber),
        default: []
      ].append(index)
    }
    return groups.keys.filter { (groups[$0]?.count ?? 0) > 1 }
      .sorted { ($0.name, $0.discNumber) < ($1.name, $1.discNumber) }
      .compactMap { key in
        let members = groups[key] ?? []
        var counts = [AlbumIdentity: Int]()
        for index in members { counts[albums[index].identity] = albums[index].trackIndices.count }

        var reasons = Set<AlbumSplitReason>()
        let byOwner = Dictionary(grouping: counts.keys, by: \.owner)
        if byOwner.values.contains(where: { $0.count > 1 }) { reasons.insert(.sameOwnerDiffers) }
        if byOwner.count > 1 && counts.keys.contains(where: \.compilation) {
          reasons.insert(.compilationOwnersDiffer)
        }
        guard !reasons.isEmpty else { return nil }

        let variants = counts.sorted { lhs, rhs in
          if lhs.value != rhs.value { return lhs.value > rhs.value }
          return lhs.key.sortKey.lexicographicallyPrecedes(rhs.key.sortKey)
        }
        let common = variants[0].key
        let outliers = members.filter { albums[$0].identity != common }
          .flatMap { albums[$0].trackIndices }.map { tracks[$0].persistentID }.sorted()
        let variantText = variants.map {
          "(owner=\($0.key.owner) trackCount=\($0.key.trackCount) discCount=\($0.key.discCount) compilation=\($0.key.compilation) tracks=\($0.value))"
        }.joined(separator: " ")
        let reasonText = reasons.sorted().map(\.rawValue).joined(separator: ",")
        let outlierText = outliers.map(String.init).joined(separator: ",")
        return AlbumFinding(
          persistentID: nil, code: .albumSplit,
          detail:
            "album=\(key.name) discNumber=\(key.discNumber) reasons=\(reasonText) variants=\(variantText) outliers=\(outlierText)",
          related: outliers
        )
      }
  }
}

extension Array where Element == Track {
  /// One finding for each album name and disc number that would become more than one album row
  /// for a reason in `AlbumSplitReason`.
  package var albumSplitFindings: [AlbumFinding] { AlbumIndex(self).albumSplitFindings }
}

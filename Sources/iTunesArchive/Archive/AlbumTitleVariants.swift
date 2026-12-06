//
//  AlbumTitleVariants.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation

private struct TitleKey: Hashable {
  let owner: String
  /// The title in lowercase, so "Fade" and "fade (Bonus)" are the same title.
  let title: String
}

extension AlbumIndex {
  /// One finding for each album of one owner that has more than one name with the same title once
  /// the suffixes are taken off, such as "Fade" and "Fade (Bonus)", "Embryonic" and "Embryonic
  /// (Alternate)", or "Substance [Disc 1]" and "Substance (Remastered)". These are albums that
  /// Music does not group, which is what a suffix of a bonus disc, an edition or a volume does.
  /// Some are meant, such as a remaster next to the original, and some are a disc that has a name
  /// of its own, which is the point of the finding.
  ///
  /// An album that `discNameFindings` already has, because only the disc markers differ, is not
  /// found again. Like `albumSplit`, it only logs: the names are for Music to fix.
  package var albumTitleVariantFindings: [AlbumFinding] {
    var suffixes = AlbumNameSuffixes(cache: names)
    var groups = [TitleKey: [Int]]()
    for (index, album) in albums.enumerated() {
      let key = TitleKey(
        owner: album.identity.owner,
        title: suffixes.withoutSuffixes(album.identity.name).lowercased())
      groups[key, default: []].append(index)
    }
    return groups.keys.filter { !$0.title.isEmpty }.sorted {
      ($0.owner, $0.title) < ($1.owner, $1.title)
    }
    .compactMap { key in
      let byName = nameStats(of: groups[key] ?? [])
      guard byName.count > 1 else { return nil }
      // Only the disc markers differ: that is `discNameMismatch`.
      let withoutMarkers = Set(byName.keys.map { suffixes.withoutDiscMarker($0).name })
      guard withoutMarkers.count > 1 else { return nil }
      let title = byName.keys.sorted().first.map { suffixes.withoutSuffixes($0) } ?? key.title
      return AlbumFinding(
        persistentID: nil, code: .albumTitleVariant,
        detail: "title=\(title) owner=\(key.owner) names=\(byName.namesDetail)")
    }
  }
}

extension Array where Element == Track {
  /// One finding for each album of one owner that has more than one name with the same title once
  /// the suffixes are taken off, such as "Fade" and "Fade (Bonus)", "Embryonic" and "Embryonic
  /// (Alternate)", or "Substance [Disc 1]" and "Substance (Remastered)". These are albums that
  /// Music does not group, which is what a suffix of a bonus disc, an edition or a volume does.
  ///
  /// An album that `discNameFindings` already has, because only the disc markers differ, is not
  /// found again. Like `albumSplit`, it only logs: the names are for Music to fix.
  package var albumTitleVariantFindings: [AlbumFinding] {
    AlbumIndex(self).albumTitleVariantFindings
  }
}

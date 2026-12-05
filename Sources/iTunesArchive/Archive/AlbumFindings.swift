//
//  AlbumFindings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation

extension Array where Element == Track {
  /// Every album finding of the tracks of a snapshot, in the order they are written: the album
  /// split, the duplicate track numbers, the compilation flag, the disc names and the title
  /// variants. Each is a function of the tracks alone, so a caller can work them out at once
  /// (`ArchiveState.apply` does them one after the other) and give them in this order.
  package var albumFindings: [AlbumFinding] {
    albumSplitFindings + duplicateTrackNumberFindings + compilationFlagFindings
      + discNameFindings + albumTitleVariantFindings
  }
}

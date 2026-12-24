//
//  AlbumFinding.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

struct AlbumFinding: Equatable, Sendable {
  let persistentID: UInt?
  let code: AlbumFindingCode
  let detail: String
  /// The tracks that the finding is about besides `persistentID`. For a split album, the tracks
  /// that are not in the most common variant.
  var related: [UInt] = []
}

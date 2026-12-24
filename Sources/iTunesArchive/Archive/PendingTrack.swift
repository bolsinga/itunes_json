//
//  PendingTrack.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// What a track that is not valid yet has shown, so that its history is folded once it is. See RFC
/// 0005, "Invalid tracks".
struct PendingTrack: Codable, Hashable, Sendable {
  struct Observation: Codable, Hashable, Sendable {
    let tag: String
    let count: Int
    let date: String?
  }

  /// The first non-empty date added and release date the track had.
  var added: String?
  var released: String?
  /// The play count and play date when they changed, oldest first.
  var observations = [Observation]()
}

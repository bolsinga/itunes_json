//
//  AlbumIdentity.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

/// One album row: each disc is its own album.
struct AlbumIdentity: Hashable, Sendable {
  let owner: String
  let name: String
  let trackCount: Int
  let discCount: Int
  let discNumber: Int
  let compilation: Bool
}

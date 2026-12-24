//
//  AlbumFindingCode.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

enum AlbumFindingCode: String, Sendable {
  case albumSplit
  case duplicateTrackNumber
  case compilationFlagMismatch
  case discNameMismatch
  case albumTitleVariant
}

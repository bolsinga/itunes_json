//
//  RankedItem+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import iTunesArchive

extension RankedItem {
  /// The rank, the plays and play time, and the title with its artist and album.
  func text(locale: Locale = .current) -> String {
    var line = "\(rank). \(title)"
    if let artist { line += " — \(artist)" }
    if let album { line += " — \(album)" }
    return "\(line) (\(plays) play(s), \(formattedPlayTime(locale: locale)))"
  }

  /// The rank, the album with its artist, and the times it was played through, which `plays`
  /// holds for `top album --by through`.
  var playedThroughText: String {
    var line = "\(rank). \(title)"
    if let artist { line += " — \(artist)" }
    return "\(line) (played through \(plays) time(s))"
  }
}

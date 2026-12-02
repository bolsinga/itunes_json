//
//  RankedItem+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import iTunesArchive

extension RankedItem {
  /// The rank, the plays, and the title with its artist and album.
  var text: String {
    var line = "\(rank). \(title)"
    if let artist { line += " — \(artist)" }
    if let album { line += " — \(album)" }
    return "\(line) (\(plays) play(s))"
  }
}

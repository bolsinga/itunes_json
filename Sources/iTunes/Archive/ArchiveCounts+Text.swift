//
//  ArchiveCounts+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import iTunesArchive

extension ArchiveCounts {
  var text: String {
    "\(artists) artist(s), \(albums) album(s), \(songs) song(s), \(plays) play(s)."
  }
}

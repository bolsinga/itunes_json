//
//  ListeningSession.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// Songs played one after another, with no gap longer than the limit (RFC 0008, Step 6).
package struct ListeningSession: Sendable, Hashable, Identifiable {
  /// When its first song started.
  package var start: Date
  /// When its last song ended: its start and its length.
  package var end: Date
  /// The songs played in it.
  package var songs: Int
  /// The artist with the most songs in it, or nil when it has none.
  package var artist: String?

  package var id: Date { start }

  package init(start: Date, end: Date, songs: Int, artist: String? = nil) {
    self.start = start
    self.end = end
    self.songs = songs
    self.artist = artist
  }

  /// Its seconds, from the start of its first song to the end of its last.
  package var length: TimeInterval { end.timeIntervalSince(start) }
}

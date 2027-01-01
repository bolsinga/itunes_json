//
//  AlbumPlayThrough.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/31/26.
//

import Foundation

/// A run that plays an album through (RFC 0008, Step 6): in order, and at least
/// `ListeningHistory.albumOrderWhole` of its tracks.
package struct AlbumPlayThrough: Sendable, Hashable {
  /// The index of the album in the history.
  package var album: Int
  package var title: String
  /// The artist of the album, or nil for a compilation.
  package var artist: String?
  /// When the run started.
  package var start: Date

  package init(album: Int, title: String, artist: String?, start: Date) {
    self.album = album
    self.title = title
    self.artist = artist
    self.start = start
  }
}

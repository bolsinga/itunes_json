//
//  DatePlay.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// An artist, album or song, and how often it was played on a date.
package struct DatePlay: Sendable, Hashable, Identifiable {
  /// The index of the artist, album or song in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation, and for a song.
  package var artist: String?
  /// For a song.
  package var album: String?
  package var plays: Int

  package init(id: Int, title: String, artist: String? = nil, album: String? = nil, plays: Int) {
    self.id = id
    self.title = title
    self.artist = artist
    self.album = album
    self.plays = plays
  }
}

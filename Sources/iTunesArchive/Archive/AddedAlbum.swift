//
//  AddedAlbum.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// An album of the songs added on a date, and how many of its songs were (RFC 0008, Step 7).
package struct AddedAlbum: Sendable, Hashable, Identifiable {
  /// The index of the album in the albums of the history.
  package var id: Int
  package var title: String
  /// The artist of an album that is not a compilation.
  package var artist: String?
  package var songs: Int

  package init(id: Int, title: String, artist: String? = nil, songs: Int) {
    self.id = id
    self.title = title
    self.artist = artist
    self.songs = songs
  }
}

//
//  DateAdditions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added on a date of one year, and the albums they are on.
package struct DateAdditions: Sendable, Hashable, Identifiable {
  package var year: Int
  package var songs: Int
  /// How many albums the songs are on, which can be more than `albums` has.
  package var albumCount: Int
  /// The albums with the most songs added, the most first.
  package var albums: [AddedAlbum]
  /// Whether the date was a day added in bulk (`ListeningHistory.bulkDays()`).
  package var bulk: Bool

  package var id: Int { year }

  package init(year: Int, songs: Int, albumCount: Int, albums: [AddedAlbum], bulk: Bool = false) {
    self.year = year
    self.songs = songs
    self.albumCount = albumCount
    self.albums = albums
    self.bulk = bulk
  }
}

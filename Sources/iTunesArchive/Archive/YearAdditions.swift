//
//  YearAdditions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added in a year (RFC 0008, Step 7), and the albums and artists that came with them.
package struct YearAdditions: Sendable, Hashable, Identifiable {
  package var year: Int
  package var songs: Int
  /// The albums whose first song was added in the year.
  package var albums: Int
  /// The artists whose first song was added in the year.
  package var newArtists: Int
  /// The length of the songs added, in milliseconds.
  package var duration: Int
  /// The songs of `songs` that were added on a day in bulk.
  package var bulkSongs: Int
  /// The days of the year that songs were added in bulk on.
  package var bulkDays: Int

  package var id: Int { year }

  package init(
    year: Int, songs: Int, albums: Int, newArtists: Int, duration: Int, bulkSongs: Int = 0,
    bulkDays: Int = 0
  ) {
    self.year = year
    self.songs = songs
    self.albums = albums
    self.newArtists = newArtists
    self.duration = duration
    self.bulkSongs = bulkSongs
    self.bulkDays = bulkDays
  }
}

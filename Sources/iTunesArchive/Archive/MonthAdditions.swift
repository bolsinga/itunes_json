//
//  MonthAdditions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added in a month (RFC 0008, Step 7), and the albums and artists that came with them.
package struct MonthAdditions: Sendable, Hashable, Identifiable {
  /// 1 for January to 12 for December.
  package var month: Int
  /// The start of the month in the time zone of the history.
  package var start: Date
  package var songs: Int
  /// The albums whose first song was added in the month.
  package var albums: Int
  /// The artists whose first song was added in the month.
  package var newArtists: Int
  /// The length of the songs added, in milliseconds.
  package var duration: Int
  /// The songs of `songs` that were added on a day in bulk.
  package var bulkSongs: Int
  /// The days of the month that songs were added in bulk on.
  package var bulkDays: Int

  package var id: Int { month }

  package init(
    month: Int, start: Date, songs: Int, albums: Int, newArtists: Int, duration: Int,
    bulkSongs: Int = 0, bulkDays: Int = 0
  ) {
    self.month = month
    self.start = start
    self.songs = songs
    self.albums = albums
    self.newArtists = newArtists
    self.duration = duration
    self.bulkSongs = bulkSongs
    self.bulkDays = bulkDays
  }
}

//
//  AddedDay.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// A day of a calendar of the songs added (RFC 0008, Step 7).
package struct AddedDay: Sendable, Hashable, Identifiable {
  /// The start of the day, in the time zone of the history.
  package var date: Date
  package var songs: Int
  /// The albums whose first song was added on the day.
  package var albums: Int
  /// Whether songs were added in bulk on the day (`ListeningHistory.bulkDays()`).
  package var bulk: Bool

  package var id: Date { date }

  package init(date: Date, songs: Int, albums: Int = 0, bulk: Bool = false) {
    self.date = date
    self.songs = songs
    self.albums = albums
    self.bulk = bulk
  }
}

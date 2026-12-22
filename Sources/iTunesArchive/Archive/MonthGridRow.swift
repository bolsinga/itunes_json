//
//  MonthGridRow.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// An artist, album or song of a year, and its dated plays in each month.
package struct MonthGridRow: Sendable, Hashable, Identifiable {
  /// The index of the artist, album or song in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation, or a song.
  package var artist: String?
  /// The dated plays of the year.
  package var totalPlays: Int
  /// Always 12 months, January first, with 0 for a month with no plays.
  package var months: [Int]

  package init(id: Int, title: String, artist: String?, totalPlays: Int, months: [Int]) {
    self.id = id
    self.title = title
    self.artist = artist
    self.totalPlays = totalPlays
    self.months = months
  }
}

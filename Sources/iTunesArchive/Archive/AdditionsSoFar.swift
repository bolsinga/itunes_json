//
//  AdditionsSoFar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added this year so far, and in the same days of the year before.
package struct AdditionsSoFar: Sendable, Hashable {
  /// The year of `now`.
  package var year: Int
  /// The songs added from January 1 until `now`.
  package var songs: Int
  /// The songs added from January 1 of the year before until the same time of it.
  package var lastYearSongs: Int

  package init(year: Int, songs: Int, lastYearSongs: Int) {
    self.year = year
    self.songs = songs
    self.lastYearSongs = lastYearSongs
  }
}

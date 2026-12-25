//
//  MonthChanceItem.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// An artist or album, and the chance that it is played in a month (RFC 0008, "Next month").
package struct MonthChanceItem: Sendable, Hashable, Identifiable {
  /// The index in the history.
  package var id: Int
  package var title: String
  /// The artist of an album, or nil for an artist or a compilation.
  package var artist: String?
  /// The chance of a dated play in the month.
  package var chance: Double
  /// The months of the year before with a dated play.
  package var monthsPlayed: Int
  /// The start of the last month with a dated play.
  package var lastMonth: Date

  package init(
    id: Int, title: String, artist: String? = nil, chance: Double, monthsPlayed: Int,
    lastMonth: Date
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.chance = chance
    self.monthsPlayed = monthsPlayed
    self.lastMonth = lastMonth
  }
}

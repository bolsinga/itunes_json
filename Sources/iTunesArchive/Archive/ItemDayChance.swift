//
//  ItemDayChance.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// How likely a day is to have a play of an artist or album (RFC 0008, Step 4).
package struct ItemDayChance: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// The days of the window that have a dated play of the item.
  package var days: Int
  /// The chance, 0 to 1, that a day has a play of the item: the middle of the range.
  package var chance: Double
  /// The range of the chance, which holds it with the probability of `DayChances.level`. It is
  /// widened by how much the weeks vary.
  package var range: ClosedRange<Double>
  /// How many times more the days with a play vary from week to week than independent days do, at
  /// least 1.
  package var dispersion: Double

  package init(
    id: Int, title: String, artist: String? = nil, days: Int, chance: Double,
    range: ClosedRange<Double>, dispersion: Double = 1
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.days = days
    self.chance = chance
    self.range = range
    self.dispersion = dispersion
  }
}

//
//  ItemChange.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// How an artist or album was played lately against before, as shares of all the plays of each
/// window (RFC 0008, Step 3).
package struct ItemChange: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// The plays of the item before and lately. The plays that have no time are spread over the time
  /// they were played in (Step 2), so these can be fractions of a play.
  package var before: Double
  package var lately: Double
  /// How many times its share of the plays lately is its share before: the middle of the range.
  package var ratio: Double
  /// The range of the ratio, which holds it with the probability of `RisingAndFalling.level`.
  package var range: ClosedRange<Double>

  package init(
    id: Int, title: String, artist: String?, before: Double, lately: Double, ratio: Double,
    range: ClosedRange<Double>
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.before = before
    self.lately = lately
    self.ratio = ratio
    self.range = range
  }
}

//
//  ItemTrend.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// How an artist or album was played over the years: the trend of its share of all the plays of
/// each period.
package struct ItemTrend: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// The periods that the item is judged over, the first and the last.
  package var first: DateInterval
  package var last: DateInterval
  /// How many periods it is judged over.
  package var periods: Int
  /// Its plays in those periods. The plays that have no time are spread over the time they were
  /// played in (Step 2), so this can have fractions of a play.
  package var plays: Double
  /// How many times as much of all the plays it has each year: the middle of the range.
  package var perYear: Double
  /// The range of `perYear`, which holds it with the probability of `LongRun.level`.
  package var range: ClosedRange<Double>
  /// Its share of the plays of each period of the long run, 0 to 1, or nil for a period before it
  /// is followed or with no plays in the library.
  package var shares: [Double?]
  /// The share of the steady change that fits best, for the same periods.
  package var fitted: [Double?]

  /// How many times its share at the start of its periods it has at the end, on the line that fits
  /// best.
  package var change: Double {
    guard let first = fitted.compactMap({ $0 }).first, let last = fitted.compactMap({ $0 }).last,
      first > 0
    else { return 1 }
    return last / first
  }

  package init(
    id: Int, title: String, artist: String?, first: DateInterval, last: DateInterval, periods: Int,
    plays: Double, perYear: Double, range: ClosedRange<Double>, shares: [Double?] = [],
    fitted: [Double?] = []
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.first = first
    self.last = last
    self.periods = periods
    self.plays = plays
    self.perYear = perYear
    self.range = range
    self.shares = shares
    self.fitted = fitted
  }
}

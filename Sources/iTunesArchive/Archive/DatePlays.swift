//
//  DatePlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// What was played on one date of one year, in the time zone of the policy.
package struct DatePlays: Sendable, Hashable, Identifiable {
  package var year: Int
  /// The dated plays of the date.
  package var plays: Int
  /// The most played of the date, the most first.
  package var items: [DatePlay]
  /// The share, 0 to 1, of the plays of the whole year that have no time. They may have been
  /// played on the date, and are in no count here.
  package var undatedShare: Double

  package var id: Int { year }

  package init(year: Int, plays: Int, items: [DatePlay], undatedShare: Double) {
    self.year = year
    self.plays = plays
    self.items = items
    self.undatedShare = undatedShare
  }
}

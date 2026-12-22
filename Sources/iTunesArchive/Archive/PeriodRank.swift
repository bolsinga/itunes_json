//
//  PeriodRank.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// How an item ranked in one period.
package struct PeriodRank: Sendable, Hashable, Identifiable {
  package var year: Int
  /// 1 for January to 12 for December, or nil for a whole year.
  package var month: Int?
  /// The place among all the items of the period, 1 for the most played, or nil when the item has
  /// no dated play in it.
  package var rank: Int?
  /// The dated plays of the item in the period.
  package var plays: Int

  package var id: Int { year * 100 + (month ?? 0) }
  package var position: Int { month ?? year }

  package init(year: Int, month: Int? = nil, rank: Int?, plays: Int) {
    self.year = year
    self.month = month
    self.rank = rank
    self.plays = plays
  }
}

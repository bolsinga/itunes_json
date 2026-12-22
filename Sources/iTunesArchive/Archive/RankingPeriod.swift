//
//  RankingPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// A year of the range, or a month of a year, which is a period of a ranking.
package struct RankingPeriod: Sendable, Hashable, Identifiable {
  package var year: Int
  /// 1 for January to 12 for December, or nil for a whole year.
  package var month: Int?
  /// 0 to 1. The plays that have no time are in no rank, so a period with a large share can rank
  /// differently with all its plays.
  package var undatedShare: Double

  package var id: Int { year * 100 + (month ?? 0) }
  /// Where the period is on the axis of its chart: the month of a month, the year of a year.
  package var position: Int { month ?? year }

  package init(year: Int, month: Int? = nil, undatedShare: Double) {
    self.year = year
    self.month = month
    self.undatedShare = undatedShare
  }
}

//
//  SeasonalMonth.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation

/// A month of the year in the seasonal decomposition of the library's plays (RFC 0008, Step 3):
/// how its plays compare with the trend, over the years that measure it.
package struct SeasonalMonth: Sendable, Hashable, Identifiable {
  /// 1 for January to 12 for December.
  package var month: Int
  /// The plays of the month as a share of the trend, averaged over the years, where 1 is the
  /// trend, so 1.15 is 15% above it. The twelve average 1. nil when fewer than two years measure
  /// the month.
  package var index: Double?
  /// The years whose month is measured.
  package var years: Int
  /// The least and the most of the years, as shares of the trend in the same scale as `index`.
  package var low: Double?
  package var high: Double?

  package var id: Int { month }

  package init(month: Int, index: Double?, years: Int, low: Double? = nil, high: Double? = nil) {
    self.month = month
    self.index = index
    self.years = years
    self.low = low
    self.high = high
  }
}

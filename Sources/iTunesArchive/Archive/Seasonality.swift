//
//  Seasonality.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation

/// The seasonal decomposition of the library's plays (RFC 0008, Step 3): how much more or less
/// each month of the year is played than the trend around it.
package struct Seasonality: Sendable, Hashable {
  /// January to December.
  package var months: [SeasonalMonth]
  /// The first and the last month that has a share of the trend, as the start of each.
  package var first: Date?
  package var last: Date?
  /// The months that have a share of the trend.
  package var measuredMonths: Int

  package init(months: [SeasonalMonth], first: Date?, last: Date?, measuredMonths: Int) {
    self.months = months
    self.first = first
    self.last = last
    self.measuredMonths = measuredMonths
  }

  /// Whether every month of the year has an index.
  package var isComplete: Bool { months.count == 12 && months.allSatisfy { $0.index != nil } }

  /// The month with the highest index and the one with the lowest.
  package var busiest: SeasonalMonth? {
    months.filter { $0.index != nil }.max { ($0.index ?? 0) < ($1.index ?? 0) }
  }
  package var quietest: SeasonalMonth? {
    months.filter { $0.index != nil }.min { ($0.index ?? 0) < ($1.index ?? 0) }
  }
}

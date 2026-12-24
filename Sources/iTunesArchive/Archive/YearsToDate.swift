//
//  YearsToDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The same days of every year of the history, to compare them.
package struct YearsToDate: Sendable, Hashable {
  /// January 1 through this day, in each year.
  package var through: MonthDay
  /// Every year from the first with a dated play to the last, oldest first.
  package var years: [YearToDate]
  /// Whether the years have the estimate of the plays that have no time.
  package var isEstimated: Bool

  package init(through: MonthDay, years: [YearToDate], isEstimated: Bool = false) {
    self.through = through
    self.years = years
    self.isEstimated = isEstimated
  }
}

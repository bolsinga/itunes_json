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

  package init(through: MonthDay, years: [YearToDate]) {
    self.through = through
    self.years = years
  }
}

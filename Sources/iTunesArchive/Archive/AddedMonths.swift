//
//  AddedMonths.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added in each month of a year (RFC 0008, Step 7).
package struct AddedMonths: Sendable, Hashable {
  package var year: Int
  /// Always 12 months, with 0 for a month that no song was added in.
  package var months: [MonthAdditions]
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  package var partialMonth: Int?
  /// The month, 1 to 12, of the first song of the history, when it is in the year.
  package var firstMonth: Int?

  package init(
    year: Int, months: [MonthAdditions], partialMonth: Int? = nil, firstMonth: Int? = nil
  ) {
    self.year = year
    self.months = months
    self.partialMonth = partialMonth
    self.firstMonth = firstMonth
  }

  /// The months that have happened: all of them, or those until the month that is not over.
  package var pastMonths: [MonthAdditions] {
    months.filter { $0.month <= (partialMonth ?? 12) }
  }

  package var songs: Int { months.reduce(0) { $0 + $1.songs } }
}

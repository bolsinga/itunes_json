//
//  YearPlaysByAdded.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The dated plays of a year by when their songs were added (RFC 0008, Step 7, "New music or old
/// favorites").
package struct YearPlaysByAdded: Sendable, Hashable, Identifiable {
  package var year: Int
  /// The plays of songs added in the year. A song whose date added is after the play, which a date
  /// that Music reset can make, is counted here too.
  package var addedThatYear: Int
  /// The plays of songs added in the year before.
  package var addedYearBefore: Int
  /// The plays of songs added before the year before.
  package var addedEarlier: Int
  /// The plays of songs that have no date added, which are in none of the others.
  package var noDateAdded: Int

  package var id: Int { year }

  package init(
    year: Int, addedThatYear: Int, addedYearBefore: Int, addedEarlier: Int, noDateAdded: Int = 0
  ) {
    self.year = year
    self.addedThatYear = addedThatYear
    self.addedYearBefore = addedYearBefore
    self.addedEarlier = addedEarlier
    self.noDateAdded = noDateAdded
  }

  /// The plays of songs that have a date added, which the shares are of.
  package var counted: Int { addedThatYear + addedYearBefore + addedEarlier }

  /// The share of `counted` that is of songs added that year, the year before and earlier, or nil
  /// when none is counted.
  package var shares: (thatYear: Double, yearBefore: Double, earlier: Double)? {
    guard counted > 0 else { return nil }
    let total = Double(counted)
    return (
      Double(addedThatYear) / total, Double(addedYearBefore) / total, Double(addedEarlier) / total
    )
  }
}

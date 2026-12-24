//
//  MonthPlaysByAdded.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

/// The dated plays of a month by whether their songs were added within the year before each play
/// (RFC 0008, "Discovery and comfort").
package struct MonthPlaysByAdded: Sendable, Hashable, Identifiable {
  /// The start of the month, in the time zone of the history.
  package var month: Date
  /// The plays of songs first added within the year before the play. A song whose date added is
  /// after the play, which a date that Music reset can make, is counted here too.
  package var addedWithinYear: Int
  /// The plays of songs first added more than a year before the play.
  package var addedLongerAgo: Int
  /// The plays of songs that have no date added, which are in neither of the others.
  package var noDateAdded: Int

  package var id: Date { month }

  package init(month: Date, addedWithinYear: Int, addedLongerAgo: Int, noDateAdded: Int = 0) {
    self.month = month
    self.addedWithinYear = addedWithinYear
    self.addedLongerAgo = addedLongerAgo
    self.noDateAdded = noDateAdded
  }

  /// The plays of songs that have a date added, which the share is of.
  package var counted: Int { addedWithinYear + addedLongerAgo }

  /// The share of `counted` that is of songs added within the year before, or nil when none is
  /// counted.
  package var newShare: Double? {
    counted > 0 ? Double(addedWithinYear) / Double(counted) : nil
  }
}

//
//  YearToDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The dated plays of one year from January 1 through a day.
package struct YearToDate: Sendable, Hashable, Identifiable {
  package var year: Int
  /// The dated plays in the window.
  package var plays: Int
  /// 0 to 1. The plays of the window that have no time, which are not in `plays`.
  package var undatedShare: Double
  /// Whether the window is over, so that every day in it has happened. The window of the current
  /// year is not when its last day is today or after: it has only the plays so far.
  package var complete: Bool

  package var id: Int { year }

  package init(year: Int, plays: Int, undatedShare: Double, complete: Bool) {
    self.year = year
    self.plays = plays
    self.undatedShare = undatedShare
    self.complete = complete
  }
}

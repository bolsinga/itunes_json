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
  /// The plays that have no time put in the window by the estimate, as fractions of a play.
  package var estimatedPlays: Double
  /// 0 to 1. The plays of the window that have no time and are not in `plays`, or with the
  /// estimate, in neither `plays` nor `estimatedPlays`.
  package var undatedShare: Double
  /// Whether the window is over, so that every day in it has happened. The window of the current
  /// year is not when its last day is today or after: it has only the plays so far.
  package var complete: Bool

  package var id: Int { year }

  /// The dated and estimated plays of the window.
  package var totalPlays: Double { Double(plays) + estimatedPlays }

  package init(
    year: Int, plays: Int, estimatedPlays: Double = 0, undatedShare: Double, complete: Bool
  ) {
    self.year = year
    self.plays = plays
    self.estimatedPlays = estimatedPlays
    self.undatedShare = undatedShare
    self.complete = complete
  }
}

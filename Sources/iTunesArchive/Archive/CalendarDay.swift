//
//  CalendarDay.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// One day of a year, in the time zone of the policy.
package struct CalendarDay: Sendable, Hashable, Identifiable {
  /// The start of the day.
  package var date: Date
  /// The dated plays of the day.
  package var plays: Int
  /// The plays that have no time put in the day by the estimate, as fractions of a play.
  package var estimatedPlays: Double

  package var id: Date { date }

  package init(date: Date, plays: Int, estimatedPlays: Double = 0) {
    self.date = date
    self.plays = plays
    self.estimatedPlays = estimatedPlays
  }

  /// The dated and estimated plays of the day.
  package var totalPlays: Double { Double(plays) + estimatedPlays }
}

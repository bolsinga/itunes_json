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

  package var id: Date { date }

  package init(date: Date, plays: Int) {
    self.date = date
    self.plays = plays
  }
}

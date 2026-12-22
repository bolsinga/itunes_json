//
//  YearCalendar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// The days of a year with their dated plays.
package struct YearCalendar: Sendable, Hashable {
  package var year: Int
  /// Every day of the year, January 1 first: 365 or 366.
  package var days: [CalendarDay]
  /// The plays of the year that have no time, so that they are in no day.
  package var undated: Int
  /// The index in `days` of the day that the time that was asked for is in, which is not over yet.
  /// The days after it have not happened.
  package var partialDay: Int?

  package init(year: Int, days: [CalendarDay], undated: Int, partialDay: Int?) {
    self.year = year
    self.days = days
    self.undated = undated
    self.partialDay = partialDay
  }

  /// The dated plays of all the days.
  package var datedPlays: Int { days.reduce(0) { $0 + $1.plays } }
  /// The days that have a dated play.
  package var daysWithPlays: Int { days.filter { $0.plays > 0 }.count }
  /// The most dated plays that a day has, for the top of a color scale.
  package var busiestDay: Int { days.map(\.plays).max() ?? 0 }

  /// Whether a day has not happened yet.
  package func isFuture(_ index: Int) -> Bool {
    partialDay.map { index > $0 } ?? false
  }
}

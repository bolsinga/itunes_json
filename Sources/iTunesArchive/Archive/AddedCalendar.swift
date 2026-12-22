//
//  AddedCalendar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The days of a year with the songs added on each.
package struct AddedCalendar: Sendable, Hashable {
  package var year: Int
  /// Every day of the year, January 1 first: 365 or 366.
  package var days: [AddedDay]
  /// The index in `days` of the day that the time that was asked for is in, which is not over yet.
  /// The days after it have not happened.
  package var partialDay: Int?

  package init(year: Int, days: [AddedDay], partialDay: Int?) {
    self.year = year
    self.days = days
    self.partialDay = partialDay
  }

  /// The songs added on all the days.
  package var songs: Int { days.reduce(0) { $0 + $1.songs } }
  /// The days that songs were added on.
  package var daysWithSongs: Int { days.filter { $0.songs > 0 }.count }
  /// The days that songs were added in bulk on.
  package var bulkDays: [AddedDay] { days.filter(\.bulk) }
  /// The most songs that a day not added in bulk has, for the top of a color scale. A day added in
  /// bulk would make every other day the palest color.
  package var busiestDay: Int { days.filter { !$0.bulk }.map(\.songs).max() ?? 0 }

  /// Whether a day has not happened yet.
  package func isFuture(_ index: Int) -> Bool {
    partialDay.map { index > $0 } ?? false
  }
}

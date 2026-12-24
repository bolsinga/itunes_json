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
  /// The plays of the year that have no time and are in no day. With the estimate, those are the
  /// plays whose snapshots are too far apart for them to be put in days.
  package var undated: Int
  /// Whether the days have the estimate of the plays that have no time.
  package var isEstimated: Bool
  /// The index in `days` of the day that the time that was asked for is in, which is not over yet.
  /// The days after it have not happened.
  package var partialDay: Int?

  package init(
    year: Int, days: [CalendarDay], undated: Int, partialDay: Int?, isEstimated: Bool = false
  ) {
    self.year = year
    self.days = days
    self.undated = undated
    self.partialDay = partialDay
    self.isEstimated = isEstimated
  }

  /// The dated plays of all the days.
  package var datedPlays: Int { days.reduce(0) { $0 + $1.plays } }
  /// The estimated plays of all the days.
  package var estimatedPlays: Double { days.reduce(0) { $0 + $1.estimatedPlays } }
  /// The days that have a play, dated or estimated.
  package var daysWithPlays: Int { days.filter { $0.totalPlays > 0 }.count }
  /// The most plays, dated and estimated, that a day has, for the top of a color scale.
  package var busiestDay: Double { days.map(\.totalPlays).max() ?? 0 }

  /// Whether a day has not happened yet.
  package func isFuture(_ index: Int) -> Bool {
    partialDay.map { index > $0 } ?? false
  }
}

//
//  MonthDay.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// A day of a year, without the year. February has 29 days, so that its last day can be chosen. A
/// year that has no February 29 has the plays through it of February 28.
package struct MonthDay: Sendable, Hashable {
  /// 1 for January to 12 for December.
  package var month: Int
  package var day: Int

  /// The days of a month in a leap year.
  package static func days(in month: Int) -> Int {
    days(in: month, hasLeapYear: true)
  }

  /// The days of a month that a history can have, which has only 28 in February when none of its
  /// years is a leap year.
  package static func days(in month: Int, hasLeapYear: Bool) -> Int {
    switch month {
    case 2: hasLeapYear ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  /// A month and day that are not a day are the nearest day that is.
  package init(month: Int, day: Int) {
    self.month = min(max(month, 1), 12)
    self.day = min(max(day, 1), Self.days(in: self.month))
  }
}

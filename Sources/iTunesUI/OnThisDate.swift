//
//  OnThisDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI

/// A month and a day, of any year. A month or day that is not one is today's.
struct OnThisDate: Hashable, Codable, Sendable {
  var month: Int
  var day: Int

  /// - Parameter month: 1 to 12, or another number for today's month.
  /// - Parameter day: 1 to the days of the month (29 for February), or another number for today's
  ///   day, or the last day of the month if that is past it.
  init(month: Int, day: Int, in timeZone: TimeZone, now: Date = .now) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let today = calendar.dateComponents([.month, .day], from: now)
    self.month = (1...12).contains(month) ? month : (today.month ?? 1)
    let days = Self.days(in: self.month)
    let chosen = (1...days).contains(day) ? day : (day == 0 ? (today.day ?? 1) : days)
    self.day = min(chosen, days)
  }

  /// The days of a month in a leap year, so that February 29 can be chosen.
  static func days(in month: Int) -> Int {
    switch month {
    case 2: 29
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  /// "On this date, December 6".
  func title(locale: Locale = .current) -> String {
    let date = ReportWording.monthAndDay(month: month, day: day, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "On this date, \(date)", locale: locale, bundle: #bundle,
        comment:
          "The title of what was played on a date in each year. The variable is a month and a day, such as December 6."
      ))
  }
}

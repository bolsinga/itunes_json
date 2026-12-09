//
//  ListeningHistory+YearToDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// A day of a year, without the year. February has 29 days, so that its last day can be chosen. A
/// year that has no February 29 has the plays through it of February 28.
public struct MonthDay: Sendable, Hashable {
  /// 1 for January to 12 for December.
  public var month: Int
  public var day: Int

  /// The days of a month in a leap year.
  public static func days(in month: Int) -> Int {
    days(in: month, hasLeapYear: true)
  }

  /// The days of a month that a history can have, which has only 28 in February when none of its
  /// years is a leap year.
  public static func days(in month: Int, hasLeapYear: Bool) -> Int {
    switch month {
    case 2: hasLeapYear ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  /// A month and day that are not a day are the nearest day that is.
  public init(month: Int, day: Int) {
    self.month = min(max(month, 1), 12)
    self.day = min(max(day, 1), Self.days(in: self.month))
  }
}

/// The dated plays of one year from January 1 through a day.
public struct YearToDate: Sendable, Hashable, Identifiable {
  public var year: Int
  /// The dated plays in the window.
  public var plays: Int
  /// 0 to 1. The plays of the window that have no time, which are not in `plays`.
  public var undatedShare: Double
  /// Whether the window is over, so that every day in it has happened. The window of the current
  /// year is not when its last day is today or after: it has only the plays so far.
  public var complete: Bool

  public var id: Int { year }

  public init(year: Int, plays: Int, undatedShare: Double, complete: Bool) {
    self.year = year
    self.plays = plays
    self.undatedShare = undatedShare
    self.complete = complete
  }
}

/// The same days of every year of the history, to compare them.
public struct YearsToDate: Sendable, Hashable {
  /// January 1 through this day, in each year.
  public var through: MonthDay
  /// Every year from the first with a dated play to the last, oldest first.
  public var years: [YearToDate]

  public init(through: MonthDay, years: [YearToDate]) {
    self.through = through
    self.years = years
  }
}

extension ListeningHistory {
  /// The dated plays of each year from January 1 through a day, in the time zone of the policy.
  /// A leap year has February 29 in a window that is through it or after it, and so one more day
  /// than the other years. Through February 29, a year that has none is through February 28.
  /// - Parameter through: The last day of the window. The default is yesterday, so that the window
  ///   of the current year is over, or today on January 1.
  /// - Parameter now: The time that is not over yet, which is today for the default. The window of
  ///   a year that has days after it is not `complete`.
  public func yearsToDate(through: MonthDay? = nil, now: Date = .now) -> YearsToDate {
    let calendar = calendar
    var day = through ?? Self.yesterday(of: now, in: calendar)
    guard let firstYear = years.first, let lastYear = years.last else {
      return YearsToDate(through: day, years: [])
    }
    // February 29 is a day of the years that have one, so with none it is February 28.
    if day.month == 2, day.day == 29, !(firstYear...lastYear).contains(where: Self.isLeap) {
      day = MonthDay(month: 2, day: 28)
    }
    let years = (firstYear...lastYear).map { year -> YearToDate in
      let start = startOfYear(year, in: calendar)
      let dayStart = calendar.date(
        from: DateComponents(
          year: year, month: day.month,
          day: day.month == 2 && day.day == 29 && !Self.isLeap(year) ? 28 : day.day))
      let end = dayStart.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
      guard let end else {
        return YearToDate(year: year, plays: 0, undatedShare: 0, complete: false)
      }
      let rows = firstRow(notBefore: start)..<firstRow(notBefore: end)
      let dated = rows.count
      let undated = plays[rows].reduce(0) { $0 + $1 - 1 }
      let total = dated + undated
      return YearToDate(
        year: year, plays: dated, undatedShare: total == 0 ? 0 : Double(undated) / Double(total),
        complete: end <= now)
    }
    return YearsToDate(through: day, years: years)
  }

  /// The day before the day that a time is in, or that day on January 1, as a month and day.
  private static func yesterday(of now: Date, in calendar: Calendar) -> MonthDay {
    let today = calendar.startOfDay(for: now)
    let day =
      calendar.date(byAdding: .day, value: -1, to: today).flatMap {
        calendar.component(.year, from: $0) == calendar.component(.year, from: today) ? $0 : nil
      } ?? today
    let parts = calendar.dateComponents([.month, .day], from: day)
    return MonthDay(month: parts.month ?? 1, day: parts.day ?? 1)
  }

  /// Whether a year has February 29.
  public static func isLeap(_ year: Int) -> Bool {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  }
}

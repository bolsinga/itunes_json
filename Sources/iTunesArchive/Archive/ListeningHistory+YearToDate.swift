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
  /// Whether a snapshot was made after the day was over, so that the plays of the window were all
  /// found. When it is not, the plays are only those of the snapshots so far.
  public var observed: Bool

  public var id: Int { year }

  public init(year: Int, plays: Int, undatedShare: Double, observed: Bool) {
    self.year = year
    self.plays = plays
    self.undatedShare = undatedShare
    self.observed = observed
  }
}

/// The same days of every year of the history, to compare them.
public struct YearsToDate: Sendable, Hashable {
  /// January 1 through this day, in each year.
  public var through: MonthDay
  /// Every year from the first with a dated play to the last, oldest first.
  public var years: [YearToDate]
  /// The day of the latest snapshot, as the start of the day in UTC, or nil when no snapshot has a
  /// date.
  public var lastSnapshot: Date?

  public init(through: MonthDay, years: [YearToDate], lastSnapshot: Date?) {
    self.through = through
    self.years = years
    self.lastSnapshot = lastSnapshot
  }
}

extension ListeningHistory {
  /// The day of the latest snapshot, as the start of the day in UTC.
  public var lastSnapshot: Date? { snapshotDates.compactMap { $0 }.max() }

  /// The latest day that a snapshot was made after, in the time zone of the policy: the day before
  /// the day that the latest snapshot is of. The time of day of a snapshot is not kept, so a
  /// snapshot of a day is not known to be after the end of that day. nil when no snapshot has a
  /// date.
  public var latestCompleteDay: MonthDay? {
    guard let last = lastSnapshot else { return nil }
    let calendar = calendar
    guard let before = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: last))
    else { return nil }
    let parts = calendar.dateComponents([.month, .day], from: before)
    return MonthDay(month: parts.month ?? 1, day: parts.day ?? 1)
  }

  /// The dated plays of each year from January 1 through a day, in the time zone of the policy.
  /// A leap year has February 29 in a window that is through it or after it, and so one more day
  /// than the other years. Through February 29, a year that has none is through February 28.
  /// - Parameter through: The last day of the window. The default is the latest day that a
  ///   snapshot was made after, or today when no snapshot has a date.
  /// - Parameter now: Today, for the default.
  public func yearsToDate(through: MonthDay? = nil, now: Date = .now) -> YearsToDate {
    let calendar = calendar
    var day =
      through ?? latestCompleteDay
      ?? {
        let today = calendar.dateComponents([.month, .day], from: now)
        return MonthDay(month: today.month ?? 1, day: today.day ?? 1)
      }()
    let last = lastSnapshot
    guard let firstYear = years.first, let lastYear = years.last else {
      return YearsToDate(through: day, years: [], lastSnapshot: last)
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
      // A snapshot of a day is a time in that day, so only one of a later day is known to be after
      // this one.
      let end = dayStart.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
      guard let end else {
        return YearToDate(year: year, plays: 0, undatedShare: 0, observed: false)
      }
      let rows = firstRow(notBefore: start)..<firstRow(notBefore: end)
      let dated = rows.count
      let undated = plays[rows].reduce(0) { $0 + $1 - 1 }
      let total = dated + undated
      return YearToDate(
        year: year, plays: dated, undatedShare: total == 0 ? 0 : Double(undated) / Double(total),
        observed: last.map { $0 >= end } ?? false)
    }
    return YearsToDate(through: day, years: years, lastSnapshot: last)
  }

  /// Whether a year has February 29.
  public static func isLeap(_ year: Int) -> Bool {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  }
}

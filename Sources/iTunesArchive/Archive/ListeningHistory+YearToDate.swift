//
//  ListeningHistory+YearToDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

extension ListeningHistory {
  /// The dated plays of each year from January 1 through a day, in the time zone of the policy.
  /// A leap year has February 29 in a window that is through it or after it, and so one more day
  /// than the other years. Through February 29, a year that has none is through February 28.
  /// - Parameter through: The last day of the window. The default is yesterday, so that the window
  ///   of the current year is over, or today on January 1.
  /// - Parameter now: The time that is not over yet, which is today for the default. The window of
  ///   a year that has days after it is not `complete`.
  /// - Parameter estimate: Whether the plays that have no time are spread over the days of their
  ///   span, when their snapshots are close enough (`daySpans(in:)`).
  package func yearsToDate(through: MonthDay? = nil, now: Date = .now, estimate: Bool = false)
    -> YearsToDate
  {
    let calendar = calendar
    let spans = estimate ? daySpans(in: calendar) : []
    var day = through ?? Self.yesterday(of: now, in: calendar)
    guard let firstYear = years.first, let lastYear = years.last else {
      return YearsToDate(through: day, years: [], isEstimated: estimate)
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
      guard estimate else {
        let undated = plays[rows].reduce(0) { $0 + $1 - 1 }
        let total = dated + undated
        return YearToDate(
          year: year, plays: dated,
          undatedShare: total == 0 ? 0 : Double(undated) / Double(total), complete: end <= now)
      }
      let (estimated, unplaced) = estimatedDays(
        in: EstimateBuckets(starts: [start, end], halfLife: undatedHalfLife), spans: spans)
      let total = Double(dated) + estimated[0] + Double(unplaced)
      return YearToDate(
        year: year, plays: dated, estimatedPlays: estimated[0],
        undatedShare: total == 0 ? 0 : Double(unplaced) / total, complete: end <= now)
    }
    return YearsToDate(through: day, years: years, isEstimated: estimate)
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
  package static func isLeap(_ year: Int) -> Bool {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  }
}

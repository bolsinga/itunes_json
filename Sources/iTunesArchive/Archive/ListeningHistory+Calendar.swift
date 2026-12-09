//
//  ListeningHistory+Calendar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// One day of a year, in the time zone of the policy.
public struct CalendarDay: Sendable, Hashable, Identifiable {
  /// The start of the day.
  public var date: Date
  /// The dated plays of the day.
  public var plays: Int

  public var id: Date { date }

  public init(date: Date, plays: Int) {
    self.date = date
    self.plays = plays
  }
}

/// The days of a year with their dated plays.
public struct YearCalendar: Sendable, Hashable {
  public var year: Int
  /// Every day of the year, January 1 first: 365 or 366.
  public var days: [CalendarDay]
  /// The plays of the year that have no time, so that they are in no day.
  public var undated: Int
  /// The index in `days` of the day that the time that was asked for is in, which is not over yet.
  /// The days after it have not happened.
  public var partialDay: Int?

  public init(year: Int, days: [CalendarDay], undated: Int, partialDay: Int?) {
    self.year = year
    self.days = days
    self.undated = undated
    self.partialDay = partialDay
  }

  /// The dated plays of all the days.
  public var datedPlays: Int { days.reduce(0) { $0 + $1.plays } }
  /// The days that have a dated play.
  public var daysWithPlays: Int { days.filter { $0.plays > 0 }.count }
  /// The most dated plays that a day has, for the top of a color scale.
  public var busiestDay: Int { days.map(\.plays).max() ?? 0 }

  /// Whether a day has not happened yet.
  public func isFuture(_ index: Int) -> Bool {
    partialDay.map { index > $0 } ?? false
  }
}

extension ListeningHistory {
  /// The dated plays of each day of a year, in the time zone of the policy. A play is in the day
  /// that its time is in.
  /// - Parameter now: The time that is not over yet. Its day is `partialDay`.
  public func yearCalendar(of year: Int, now: Date = .now) -> YearCalendar {
    let calendar = calendar
    let yearEnd = startOfYear(year + 1, in: calendar)
    var starts = [startOfYear(year, in: calendar)]
    while let next = calendar.date(byAdding: .day, value: 1, to: starts[starts.count - 1]),
      next < yearEnd
    {
      starts.append(next)
    }
    starts.append(yearEnd)

    // Rows are in order of time, so a day is the rows between two starts.
    var days = [CalendarDay]()
    var row = firstRow(notBefore: starts[0])
    let first = row
    for index in 0..<(starts.count - 1) {
      let next = firstRow(notBefore: starts[index + 1], from: row)
      days.append(CalendarDay(date: starts[index], plays: next - row))
      row = next
    }
    let partial = days.indices.first { starts[$0] <= now && now < starts[$0 + 1] }
    return YearCalendar(
      year: year, days: days, undated: plays[first..<row].reduce(0) { $0 + $1 - 1 },
      partialDay: partial)
  }
}

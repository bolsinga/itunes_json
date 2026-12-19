//
//  ListeningHistory+Months.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

/// The dated plays of one month.
public struct MonthPlays: Sendable, Hashable, Identifiable {
  /// 1 for January to 12 for December.
  public var month: Int
  /// The start of the month in the time zone of the policy.
  public var start: Date
  public var plays: Int
  /// The plays that have no time, spread over the time that they were played in, as far as it falls
  /// in the month (RFC 0008, Step 2). It is a model and not a count, and 0 unless the months are
  /// estimated.
  public var estimatedPlays: Double

  public var id: Int { month }

  /// The dated and the estimated plays.
  public var totalPlays: Double { Double(plays) + estimatedPlays }

  public init(month: Int, start: Date, plays: Int, estimatedPlays: Double = 0) {
    self.month = month
    self.start = start
    self.plays = plays
    self.estimatedPlays = estimatedPlays
  }
}

/// The plays of one year by month, in the time zone of the policy.
public struct YearMonths: Sendable, Hashable {
  public var year: Int
  /// Always 12 months, with 0 for a month that has no plays.
  public var months: [MonthPlays]
  /// The plays of the year that have no time, so that they are in no month (RFC 0008, "A play that
  /// is not dated").
  public var undated: Int
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  public var partialMonth: Int?
  /// Whether the months have an estimate of the plays that have no time. Then `undated` is 0, since
  /// those plays are in the months that the estimate puts them in.
  public var isEstimated: Bool

  public init(
    year: Int, months: [MonthPlays], undated: Int, partialMonth: Int? = nil,
    isEstimated: Bool = false
  ) {
    self.year = year
    self.months = months
    self.undated = undated
    self.partialMonth = partialMonth
    self.isEstimated = isEstimated
  }

  /// The plays of the months that are estimated, which is 0 when they are not.
  public var estimatedPlays: Double { months.reduce(0) { $0 + $1.estimatedPlays } }

  public var datedPlays: Int { months.reduce(0) { $0 + $1.plays } }
  public var totalPlays: Int { datedPlays + undated }
}

extension ListeningHistory {
  /// The years that have a dated play, oldest first.
  public var years: [Int] {
    let calendar = calendar
    var years = [Int]()
    var row = 0
    while row < dates.count {
      let year = calendar.component(.year, from: dates[row])
      years.append(year)
      row = firstRow(notBefore: startOfYear(year + 1, in: calendar), from: row)
    }
    return years
  }

  /// The most dated plays that any month of any year has. A chart of the months of a year can use
  /// it for the top of its axis, so that the axis is the same for every year.
  public var busiestMonth: Int {
    years.map { year in playsByMonth(in: year).months.map(\.plays).max() ?? 0 }.max() ?? 0
  }

  /// The dated plays of each month of a year, and the plays of the year that have no time. A play
  /// is in the month and the year that its time is in, in the time zone of the policy.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`.
  public func playsByMonth(in year: Int, now: Date = .now) -> YearMonths {
    let calendar = calendar
    // The start of each month, and of the month after the last.
    let starts =
      (1...12).map { startOfMonth(year, $0, in: calendar) } + [
        startOfYear(year + 1, in: calendar)
      ]
    // Rows are in order of time, so a month is the rows between two starts.
    let rows = starts.map { firstRow(notBefore: $0) }
    let months = (0..<12).map {
      MonthPlays(month: $0 + 1, start: starts[$0], plays: rows[$0 + 1] - rows[$0])
    }
    let undated = plays[rows[0]..<rows[12]].reduce(0) { $0 + $1 - 1 }
    let partial = (0..<12).first { starts[$0] <= now && now < starts[$0 + 1] }.map { $0 + 1 }
    return YearMonths(year: year, months: months, undated: undated, partialMonth: partial)
  }

  /// The rows, the start and the end of each month of a year, January first. The rows of a month
  /// are the ones between its start and its end, since the rows are in order of time.
  func monthRanges(of year: Int, in calendar: Calendar) -> [(
    rows: Range<Int>, start: Date, end: Date
  )] {
    var row = firstRow(notBefore: startOfYear(year, in: calendar))
    return (1...12).map { month in
      let start = startOfMonth(year, month, in: calendar)
      let end =
        month == 12
        ? startOfYear(year + 1, in: calendar) : startOfMonth(year, month + 1, in: calendar)
      let next = firstRow(notBefore: end, from: row)
      defer { row = next }
      return (row..<next, start, end)
    }
  }

  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = policy.timeZone
    return calendar
  }

  func startOfYear(_ year: Int, in calendar: Calendar) -> Date {
    startOfMonth(year, 1, in: calendar)
  }

  func startOfMonth(_ year: Int, _ month: Int, in calendar: Calendar) -> Date {
    calendar.date(from: DateComponents(year: year, month: month)) ?? .distantFuture
  }

  /// The first row, at or after `start`, whose time is not before `date`. `dates` is in order.
  func firstRow(notBefore date: Date, from start: Int = 0) -> Int {
    var low = start
    var high = dates.count
    while low < high {
      let middle = (low + high) / 2
      if dates[middle] < date { low = middle + 1 } else { high = middle }
    }
    return low
  }
}

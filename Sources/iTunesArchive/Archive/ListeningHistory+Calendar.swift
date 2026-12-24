//
//  ListeningHistory+Calendar.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

extension ListeningHistory {
  /// The dated plays of each day of a year, in the time zone of the policy. A play is in the day
  /// that its time is in.
  /// - Parameter now: The time that is not over yet. Its day is `partialDay`.
  /// - Parameter estimate: Whether the plays that have no time are spread over the days of their
  ///   span, when their snapshots are close enough (`daySpans(in:)`).
  package func yearCalendar(of year: Int, now: Date = .now, estimate: Bool = false)
    -> YearCalendar
  {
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
    guard estimate else {
      return YearCalendar(
        year: year, days: days, undated: plays[first..<row].reduce(0) { $0 + $1 - 1 },
        partialDay: partial)
    }
    let (estimated, unplaced) = estimatedDays(
      in: EstimateBuckets(starts: starts, halfLife: undatedHalfLife), spans: daySpans(in: calendar))
    for index in days.indices { days[index].estimatedPlays = estimated[index] }
    return YearCalendar(
      year: year, days: days, undated: unplaced, partialDay: partial, isEstimated: true)
  }
}

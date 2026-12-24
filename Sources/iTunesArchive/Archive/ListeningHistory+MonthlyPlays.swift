//
//  ListeningHistory+MonthlyPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

extension ListeningHistory {
  /// The plays of each whole month from the month of the first play, in the time zone of the
  /// policy: its dated plays and the plays with no time spread into it (`daySpans(in:)`). The
  /// month that is not over, and the ones after it, are left out. nil when there are no plays.
  /// - Parameter now: The time that is not over yet.
  func monthlyPlays(now: Date) -> MonthlyPlays? {
    let calendar = calendar
    guard let firstDate = dates.first, let lastDate = dates.last else { return nil }
    let firstYear = calendar.component(.year, from: firstDate)
    let firstMonth = calendar.component(.month, from: firstDate)
    // The month after the last play, or the month that is not over, whichever is first.
    let end = min(
      calendar.dateInterval(of: .month, for: lastDate)?.end ?? lastDate,
      calendar.dateInterval(of: .month, for: now)?.start ?? now)
    var starts = [Date]()
    var offset = 0
    while true {
      let start = startOfMonth(
        firstYear + (firstMonth - 1 + offset) / 12, (firstMonth - 1 + offset) % 12 + 1,
        in: calendar)
      guard start < end else { break }
      starts.append(start)
      offset += 1
    }
    guard !starts.isEmpty else { return nil }
    starts.append(end)
    let buckets = EstimateBuckets(starts: starts, halfLife: undatedHalfLife)
    var plays = estimatedDays(in: buckets, spans: daySpans(in: calendar)).estimated
    for row in firstRow(notBefore: starts[0])..<firstRow(notBefore: end) {
      plays[buckets.index(of: dates[row])] += 1
    }
    let measured = (0..<buckets.count).map {
      !hasSparseSnapshots(around: DateInterval(start: starts[$0], end: starts[$0 + 1]))
    }
    return MonthlyPlays(starts: starts, plays: plays, measured: measured)
  }
}

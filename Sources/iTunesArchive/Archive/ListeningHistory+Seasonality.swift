//
//  ListeningHistory+Seasonality.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest years that measure a month for it to have an index.
  package static let seasonalYears = 2

  /// The classical multiplicative decomposition of the library's plays by month (RFC 0008, Step
  /// 3), in the time zone of the policy. A month's plays are its dated plays and the plays with no
  /// time spread into it (`daySpans(in:)`), and only a month whose snapshots are no more than
  /// `yearEarlierSnapshotGap` days apart is measured, since in a longer gap the months are the
  /// estimate and its even spread flattens the seasons. The trend of a month is the 2×12 centred
  /// moving average of the 13 months around it, which must all be measured, and its share is its
  /// plays over its trend. A month of the year's index is the mean of its shares, scaled so that
  /// the twelve average 1. The month that is not over, and the ones after it, are left out.
  /// - Parameter now: The time that is not over yet.
  package func seasonality(now: Date = .now) -> Seasonality {
    let calendar = calendar
    let empty = Seasonality(
      months: (1...12).map { SeasonalMonth(month: $0, index: nil, years: 0) }, first: nil,
      last: nil, measuredMonths: 0)
    guard let monthly = monthlyPlays(now: now), monthly.count >= 13 else { return empty }
    let starts = monthly.starts
    let plays = monthly.plays
    let measured = monthly.measured

    // The share of the trend of each month that has the 13 months around it measured.
    var shares = [[Double]](repeating: [], count: 12)
    var first: Date?
    var last: Date?
    var measuredMonths = 0
    for index in 6..<(monthly.count - 6)
    where measured[(index - 6)...(index + 6)].allSatisfy({ $0 }) {
      let around = plays[(index - 5)...(index + 5)].reduce(0, +)
      let trend = (around + (plays[index - 6] + plays[index + 6]) / 2) / 12
      guard trend > 0 else { continue }
      let month = calendar.component(.month, from: starts[index])
      shares[month - 1].append(plays[index] / trend)
      first = first ?? starts[index]
      last = starts[index]
      measuredMonths += 1
    }
    let means = shares.map {
      $0.count >= Self.seasonalYears ? $0.reduce(0, +) / Double($0.count) : nil
    }
    let known = means.compactMap { $0 }
    // The indices of the months that have one average 1.
    let scale = known.isEmpty ? 1 : Double(known.count) / known.reduce(0, +)
    let months = (1...12).map { month -> SeasonalMonth in
      let values = shares[month - 1]
      guard let mean = means[month - 1] else {
        return SeasonalMonth(month: month, index: nil, years: values.count)
      }
      return SeasonalMonth(
        month: month, index: mean * scale, years: values.count,
        low: values.min().map { $0 * scale }, high: values.max().map { $0 * scale })
    }
    return Seasonality(months: months, first: first, last: last, measuredMonths: measuredMonths)
  }
}

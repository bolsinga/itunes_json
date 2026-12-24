//
//  ListeningHistory+Levels.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest months of a level.
  package static let levelMonths = 6
  /// The fewest measured months in a row that are split into levels.
  package static let levelRunMonths = 24
  /// The penalty of a change, times the natural log of the months of the run, in units of the
  /// noise. On a real library a smaller one moved the earlier changes from one setting to the
  /// next, and on its months shuffled, which have no levels, this one found a change in about 2
  /// runs of 100.
  static let levelPenalty = 3.0

  /// The levels of the plays a month (RFC 0008, "Change points"), in the time zone of the policy.
  /// A month's plays are its dated plays and the plays with no time spread into it, and only a run
  /// of at least `levelRunMonths` measured months in a row, whose snapshots are no more than
  /// `yearEarlierSnapshotGap` days apart, is split, since in a longer gap the months are the
  /// estimate's even spread. A run is split by `LevelSplit` on the square root of the plays, which
  /// makes the noise of a count about the same at any level, into levels of at least
  /// `levelMonths`. The month that is not over, and the ones after it, are left out.
  /// - Parameter now: The time that is not over yet.
  package func listeningLevels(now: Date = .now) -> ListeningLevels {
    guard let monthly = monthlyPlays(now: now) else {
      return ListeningLevels(months: [], levels: [])
    }
    let months = (0..<monthly.count).map {
      LevelMonth(
        start: monthly.starts[$0], plays: monthly.plays[$0], measured: monthly.measured[$0])
    }
    var levels = [ListeningLevel]()
    var index = 0
    while index < monthly.count {
      guard monthly.measured[index] else {
        index += 1
        continue
      }
      var end = index
      while end < monthly.count, monthly.measured[end] { end += 1 }
      if end - index >= Self.levelRunMonths {
        let plays = Array(monthly.plays[index..<end])
        let stretches = LevelSplit.stretches(
          of: plays.map { max($0, 0).squareRoot() }, minLength: Self.levelMonths,
          penalty: Self.levelPenalty * log(Double(plays.count)))
        var before: Double?
        for stretch in stretches {
          let perMonth = plays[stretch].reduce(0, +) / Double(stretch.count)
          levels.append(
            ListeningLevel(
              start: monthly.starts[index + stretch.lowerBound],
              end: monthly.starts[index + stretch.upperBound], months: stretch.count,
              perMonth: perMonth, change: before.flatMap { $0 > 0 ? perMonth / $0 : nil }))
          before = perMonth
        }
      }
      index = end
    }
    return ListeningLevels(months: months, levels: levels)
  }
}

//
//  ListeningHistory+MonthGrid.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

extension ListeningHistory {
  /// The `limit` most played artists, albums or songs of a year, with their dated plays in each
  /// month, in the time zone of the policy. Equal plays are ordered by the title, then by the
  /// index, so the order is always the same.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`.
  package func monthGrid(in year: Int, by subject: RankingSubject, limit: Int, now: Date = .now)
    -> MonthGrid
  {
    let months = monthRanges(of: year, in: calendar)
    let range = months[0].rows.lowerBound..<months[11].rows.upperBound
    let partial = months.firstIndex { $0.start <= now && now < $0.end }.map { $0 + 1 }
    let monthTotals = months.map(\.rows.count)
    guard limit > 0, !range.isEmpty else {
      return MonthGrid(
        year: year, subject: subject, rows: [], monthTotals: monthTotals, undated: 0,
        partialMonth: partial)
    }

    // The most played of the year.
    var totals = [Int](repeating: 0, count: itemCount(of: subject))
    for row in range { totals[key(of: songIndices[row], by: subject)] += 1 }
    let leaders = totals.indices.filter { totals[$0] > 0 }
      .sorted { isBefore($0, plays: totals[$0], $1, plays: totals[$1], by: subject) }
      .prefix(limit)

    // The plays of each leader in each month, in one pass over the rows of the year.
    let positions = Dictionary(uniqueKeysWithValues: leaders.enumerated().map { ($1, $0) })
    var counts = [Int](repeating: 0, count: leaders.count * 12)
    for (month, entry) in months.enumerated() {
      for row in entry.rows {
        if let position = positions[key(of: songIndices[row], by: subject)] {
          counts[position * 12 + month] += 1
        }
      }
    }

    let rows = leaders.enumerated().map { position, leader in
      let item = self.item(at: leader, plays: totals[leader], by: subject)
      return MonthGridRow(
        id: leader, title: item.title, artist: item.artist, totalPlays: totals[leader],
        months: Array(counts[(position * 12)..<(position * 12 + 12)]))
    }
    return MonthGrid(
      year: year, subject: subject, rows: rows, monthTotals: monthTotals,
      undated: plays[range].reduce(0) { $0 + $1 - 1 }, partialMonth: partial)
  }
}

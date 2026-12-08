//
//  ListeningHistory+MonthGrid.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// An artist, album or song of a year, and its dated plays in each month.
public struct MonthGridRow: Sendable, Hashable, Identifiable {
  /// The index of the artist, album or song in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation, or a song.
  public var artist: String?
  /// The dated plays of the year.
  public var totalPlays: Int
  /// Always 12 months, January first, with 0 for a month with no plays.
  public var months: [Int]

  public init(id: Int, title: String, artist: String?, totalPlays: Int, months: [Int]) {
    self.id = id
    self.title = title
    self.artist = artist
    self.totalPlays = totalPlays
    self.months = months
  }
}

/// The most played artists, albums or songs of a year, month by month.
public struct MonthGrid: Sendable, Hashable {
  public var year: Int
  public var subject: RankingSubject
  /// The most played of the year, the most first.
  public var rows: [MonthGridRow]
  /// The dated plays of all the items in each month, January first, and not only of `rows`.
  public var monthTotals: [Int]
  /// The plays of the year that have no time, so that they are in no month.
  public var undated: Int
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  public var partialMonth: Int?

  public init(
    year: Int, subject: RankingSubject, rows: [MonthGridRow], monthTotals: [Int], undated: Int,
    partialMonth: Int?
  ) {
    self.year = year
    self.subject = subject
    self.rows = rows
    self.monthTotals = monthTotals
    self.undated = undated
    self.partialMonth = partialMonth
  }

  /// The dated plays of the year.
  public var datedPlays: Int { monthTotals.reduce(0, +) }
  /// The most dated plays that one item has in one month, for the top of a color scale.
  public var busiestCell: Int { rows.flatMap(\.months).max() ?? 0 }
}

extension ListeningHistory {
  /// The `limit` most played artists, albums or songs of a year, with their dated plays in each
  /// month, in the time zone of the policy. Equal plays are ordered by the title, then by the
  /// index, so the order is always the same.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`.
  public func monthGrid(in year: Int, by subject: RankingSubject, limit: Int, now: Date = .now)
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

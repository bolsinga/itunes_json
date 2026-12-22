//
//  MonthGrid.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The most played artists, albums or songs of a year, month by month.
package struct MonthGrid: Sendable, Hashable {
  package var year: Int
  package var subject: RankingSubject
  /// The most played of the year, the most first.
  package var rows: [MonthGridRow]
  /// The dated plays of all the items in each month, January first, and not only of `rows`.
  package var monthTotals: [Int]
  /// The plays of the year that have no time, so that they are in no month.
  package var undated: Int
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  package var partialMonth: Int?

  package init(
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
  package var datedPlays: Int { monthTotals.reduce(0, +) }
  /// The most dated plays that one item has in one month, for the top of a color scale.
  package var busiestCell: Int { rows.flatMap(\.months).max() ?? 0 }
}

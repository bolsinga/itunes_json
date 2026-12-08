//
//  MonthGridMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// Formats the most played of a year, month by month, as a Markdown heading and a table: a row for
/// each artist or album with its plays in each month and in the year, then a row with the plays of
/// all of the items in each month, and says how many plays are in no month.
///
///     grid.formatted(.markdown())
public struct MonthGridMarkdown: FormatStyle, Sendable {
  /// The language of the names of the months.
  public var locale: Locale

  public init(locale: Locale = .current) {
    self.locale = locale
  }

  public func format(_ grid: MonthGrid) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    let subjects = grid.subject == .album ? "albums" : "artists"
    var lines = ["# The \(grid.rows.count) most played \(subjects) of \(grid.year), by month"]
    guard !grid.rows.isEmpty else { return lines[0] }
    let months = calendar.shortMonthSymbols
    lines.append("")
    lines.append("| Name | " + months.joined(separator: " | ") + " | Total |")
    lines.append("|---|" + String(repeating: "---:|", count: 13))
    for row in grid.rows {
      let name = row.artist.map { "\(row.title) (\($0))" } ?? row.title
      let cells = row.months.map { $0.formatted() }
      lines.append(
        "| \(name) | " + cells.joined(separator: " | ") + " | \(row.totalPlays.formatted()) |")
    }
    let totals = grid.monthTotals.map { $0.formatted() }
    lines.append(
      "| All plays that month | " + totals.joined(separator: " | ")
        + " | \(grid.datedPlays.formatted()) |")
    lines.append("")
    lines.append(
      "\(grid.datedPlays.formatted()) plays have a time. \(grid.undated.formatted()) more are in no month, because Music does not say when they were played."
    )
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == MonthGridMarkdown {
  public static func markdown(locale: Locale = .current) -> MonthGridMarkdown {
    MonthGridMarkdown(locale: locale)
  }
}

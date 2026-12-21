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
    let count = grid.rows.count
    let year = String(grid.year)
    let title =
      grid.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "The \(count) most played albums of \(year), by month", locale: locale, bundle: #bundle,
          comment:
            "The title of the plays of the most played albums of a year in each month. The first variable is how many; the second is a year."
        ))
      : String(
        localized: LocalizedStringResource(
          "The \(count) most played artists of \(year), by month", locale: locale, bundle: #bundle,
          comment:
            "The title of the plays of the most played artists of a year in each month. The first variable is how many; the second is a year."
        ))
    var lines = ["# \(title)"]
    guard !grid.rows.isEmpty else { return lines[0] }
    lines.append("")
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var table = MarkdownTable(
      columns: [.init(MarkdownWords.name(locale: locale))]
        + (1...12).map {
          .init(ReportWording.shortMonthName($0, locale: locale), alignment: .trailing)
        }
        + [.init(ReportWording.total(locale: locale), alignment: .trailing)])
    for row in grid.rows {
      table.append(
        [MarkdownWords.name(row.title, artist: row.artist, locale: locale)]
          + row.months.map { $0.formatted(number) } + [row.totalPlays.formatted(number)])
    }
    table.append(
      [ReportWording.allPlays(locale: locale)] + grid.monthTotals.map { $0.formatted(number) }
        + [grid.datedPlays.formatted(number)])
    lines += table.lines
    lines.append("")
    lines.append(
      ReportWording.inNoMonth(dated: grid.datedPlays, undated: grid.undated, locale: locale))
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == MonthGridMarkdown {
  public static func markdown(locale: Locale = .current) -> MonthGridMarkdown {
    MonthGridMarkdown(locale: locale)
  }
}

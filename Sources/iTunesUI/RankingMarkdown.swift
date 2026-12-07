//
//  RankingMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import iTunesArchive

/// Formats the ranking of the most played over the years, or over the months of a year, as a
/// Markdown heading and a table: a row for each item, and a column for each period with its place
/// and its plays.
///
///     ranking.formatted(.markdown(title: "Most played artists"))
public struct RankingMarkdown: FormatStyle, Sendable {
  public var title: String
  /// The language of the names of the months.
  public var locale: Locale

  public init(title: String, locale: Locale = .current) {
    self.title = title
    self.locale = locale
  }

  public func format(_ ranking: RankingOverTime) -> String {
    var lines = ["# \(title)"]
    guard !ranking.items.isEmpty else { return lines[0] }
    lines.append("")
    let unit = ranking.scope == .years ? "year" : "month"
    lines.append(
      "Each \(unit) shows the place among all of the \(unit), then in brackets the plays that have a time. A dash is a \(unit) with none."
    )
    lines.append("")
    let names = ranking.periods.map { $0.name(locale: locale) }
    lines.append("| Name | " + names.joined(separator: " | ") + " | Total plays |")
    lines.append("|---|" + String(repeating: "---:|", count: names.count + 1))
    for item in ranking.items {
      let name = item.artist.map { "\(item.title) (\($0))" } ?? item.title
      let cells = item.ranks.map { place in
        place.rank.map { "#\($0) (\(place.plays.formatted()))" } ?? "–"
      }
      lines.append(
        "| \(name) | " + cells.joined(separator: " | ") + " | \(item.totalPlays.formatted()) |")
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == RankingMarkdown {
  public static func markdown(title: String, locale: Locale = .current) -> RankingMarkdown {
    RankingMarkdown(title: title, locale: locale)
  }
}

extension RankingPeriod {
  /// The year, or the month in the language of the person. A calendar that has no locale names a
  /// month "M12".
  public func name(locale: Locale = .current) -> String {
    guard let month else { return String(year) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return calendar.monthSymbols[month - 1]
  }
}

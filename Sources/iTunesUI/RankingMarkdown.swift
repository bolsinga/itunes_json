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
    lines.append(
      ranking.scope == .years
        ? String(
          localized: LocalizedStringResource(
            "Each year shows the place among all of the year, then in brackets the plays that have a time. A dash is a year with none.",
            locale: locale, bundle: #bundle,
            comment: "A note over the table of the places of the most played in each year."))
        : String(
          localized: LocalizedStringResource(
            "Each month shows the place among all of the month, then in brackets the plays that have a time. A dash is a month with none.",
            locale: locale, bundle: #bundle,
            comment: "A note over the table of the places of the most played in each month.")))
    lines.append("")
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var table = MarkdownTable(
      columns: [.init(MarkdownWords.name(locale: locale))]
        + ranking.periods.map { .init($0.name(locale: locale), alignment: .trailing) } + [
          .init(
            String(
              localized: LocalizedStringResource(
                "Total plays", locale: locale, bundle: #bundle,
                comment:
                  "The heading of the column of all the plays of an artist or album in a table of places."
              )), alignment: .trailing)
        ])
    for item in ranking.items {
      let cells = item.ranks.map { place in
        place.rank.map { rank in
          let plays = place.plays.formatted(number)
          return String(
            localized: LocalizedStringResource(
              "#\(rank) (\(plays))", locale: locale, bundle: #bundle,
              comment:
                "A place and its plays in a table of places, such as #3 (120). The first variable is the place; the second is a number of plays."
            ))
        } ?? "–"
      }
      table.append(
        [MarkdownWords.name(item.title, artist: item.artist, locale: locale)] + cells + [
          item.totalPlays.formatted(number)
        ])
    }
    lines += table.lines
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

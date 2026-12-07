//
//  RankingMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import iTunesArchive

/// Formats the ranking of the most played over the years as a Markdown heading and a table: a row
/// for each item, and a column for each year with its place and its plays.
///
///     ranking.formatted(.markdown(title: "Most played artists"))
public struct RankingMarkdown: FormatStyle, Sendable {
  public var title: String

  public init(title: String) {
    self.title = title
  }

  public func format(_ ranking: RankingOverTime) -> String {
    var lines = ["# \(title)"]
    guard !ranking.items.isEmpty else { return lines[0] }
    lines.append("")
    let years = ranking.years.map { String($0.year) }
    lines.append("| Name | " + years.joined(separator: " | ") + " | Plays |")
    lines.append("|---|" + String(repeating: "---:|", count: years.count + 1))
    for item in ranking.items {
      let name = item.artist.map { "\(item.title) (\($0))" } ?? item.title
      let cells = item.ranks.map { place in
        place.rank.map { "\($0) (\(place.plays))" } ?? "–"
      }
      lines.append("| \(name) | " + cells.joined(separator: " | ") + " | \(item.totalPlays) |")
    }
    lines.append("")
    lines.append(
      "Each cell is the place among all of the year, and its plays that have a time in brackets.")
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == RankingMarkdown {
  public static func markdown(title: String) -> RankingMarkdown {
    RankingMarkdown(title: title)
  }
}

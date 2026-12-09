//
//  YearsToDateMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of each year from January 1 through a day as a Markdown heading and a table,
/// the newest year first, with a note for each year that is not through the day yet or counts fewer plays.
///
///     years.formatted(.markdown())
public struct YearsToDateMarkdown: FormatStyle, Sendable {
  /// The language of the names of the months.
  public var locale: Locale

  public init(locale: Locale = .current) {
    self.locale = locale
  }

  public func format(_ result: YearsToDate) -> String {
    var lines = ["# Plays from January 1 through \(result.dayName(locale: locale)), by year"]
    guard !result.years.isEmpty else { return lines[0] }
    lines.append("")
    lines.append("| Year | Plays | Plays with no time | Status |")
    lines.append("|---:|---:|---:|---|")
    for year in result.years.reversed() {
      let share = year.undatedShare.formatted(.percent.precision(.fractionLength(0)))
      lines.append(
        "| \(year.year) | \(year.plays.formatted()) | \(share) | \(year.complete ? "complete" : "so far") |"
      )
    }
    lines.append("")
    lines.append(contentsOf: result.notes(locale: locale).map { "- \($0)" })
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == YearsToDateMarkdown {
  public static func markdown(locale: Locale = .current) -> YearsToDateMarkdown {
    YearsToDateMarkdown(locale: locale)
  }
}

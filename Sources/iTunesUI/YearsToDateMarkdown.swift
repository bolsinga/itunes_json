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
struct YearsToDateMarkdown: FormatStyle, Sendable {
  /// The language of the names of the months.
  var locale: Locale

  init(locale: Locale = .current) {
    self.locale = locale
  }

  func format(_ result: YearsToDate) -> String {
    var lines = ["# \(result.title(locale: locale))"]
    guard !result.years.isEmpty else { return lines[0] }
    lines.append("")
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Year", bundle: #bundle, comment: "The heading of the column of the years in a table.")
        ), alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment: "The heading of the column of the plays in a table of years.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Plays with no time", bundle: #bundle,
            comment: "The heading of the column of the share of the plays of a year with no time.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Status", bundle: #bundle,
            comment: "The heading of the column of whether a year is through the day yet."))),
    ])
    for year in result.years.reversed() {
      table.append([
        String(year.year),
        result.isEstimated
          ? ReportWording.datedAndEstimated(
            dated: year.plays, estimated: year.estimatedPlays, locale: locale)
          : year.plays.formatted(.number.locale(locale)),
        year.undatedShare.formatted(.percent.precision(.fractionLength(0)).locale(locale)),
        year.complete
          ? words(
            LocalizedStringResource(
              "complete", bundle: #bundle,
              comment: "The status of a year that is through the day, in a table."))
          : ReportWording.soFar(locale: locale),
      ])
    }
    lines += table.lines
    lines.append("")
    lines.append(contentsOf: result.notes(locale: locale).map { "- \($0)" })
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

extension FormatStyle where Self == YearsToDateMarkdown {
  static func markdown(locale: Locale = .current) -> YearsToDateMarkdown {
    YearsToDateMarkdown(locale: locale)
  }
}

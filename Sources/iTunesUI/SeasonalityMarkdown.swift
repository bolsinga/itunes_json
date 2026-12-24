//
//  SeasonalityMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation
import iTunesArchive

/// Formats the typical year of the plays as a Markdown heading, a table of the months of the year and
/// the notes.
struct SeasonalityMarkdown: FormatStyle, Sendable {
  var timeZone: TimeZone
  var locale: Locale

  init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  func format(_ seasonality: Seasonality) -> String {
    var lines = [
      "# " + SeasonalityWording.title(of: seasonality, timeZone: timeZone, locale: locale), "",
    ]
    if let summary = SeasonalityWording.summary(of: seasonality, locale: locale) {
      lines += [summary, ""]
    }
    guard seasonality.months.contains(where: { $0.index != nil }) else {
      lines.append(SeasonalityWording.unavailable(locale: locale))
      return lines.joined(separator: "\n")
    }
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(words(ChartLabels.againstTrend), alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Years", bundle: #bundle,
            comment: "The heading of the column of how many years measure each month of the year.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Least", bundle: #bundle,
            comment:
              "The heading of the column of the year furthest under the trend for each month of the year."
          )), alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Most", bundle: #bundle,
            comment:
              "The heading of the column of the year furthest over the trend for each month of the year."
          )), alignment: .trailing),
    ])
    for month in seasonality.months {
      let percent = { (value: Double?) in
        value.map { SeasonalityWording.difference($0, locale: locale) } ?? ""
      }
      table.append([
        ReportWording.monthName(month.month, locale: locale), percent(month.index),
        month.years.formatted(.number.locale(locale)), percent(month.low), percent(month.high),
      ])
    }
    lines += table.lines
    lines.append("")
    lines += SeasonalityWording.notes(of: seasonality, locale: locale).map { "- " + $0 }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

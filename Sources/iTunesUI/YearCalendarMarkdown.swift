//
//  YearCalendarMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import iTunesArchive

/// Formats the days of a year as a Markdown heading and a table with a row for each month, with
/// the days that have plays, its plays and its busiest day, then the busiest days of the year and
/// the notes. A table of the days would be 31 columns wide.
///
///     calendar.formatted(.markdown(timeZone: policy.timeZone))
public struct YearCalendarMarkdown: FormatStyle, Sendable {
  public var timeZone: TimeZone
  /// The language of the names of the months and days.
  public var locale: Locale

  public init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  public func format(_ year: YearCalendar) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    calendar.locale = locale
    var lines = ["# Plays by day, \(year.year)", ""]
    lines.append("| Month | Days with plays | Plays | Busiest day |")
    lines.append("|---|---:|---:|---|")
    let months = Dictionary(grouping: year.days) { calendar.component(.month, from: $0.date) }
    for month in months.keys.sorted() {
      let days = months[month] ?? []
      let busiest = days.filter { $0.plays > 0 }.max { ($0.plays, $1.date) < ($1.plays, $0.date) }
      let name = calendar.monthSymbols[month - 1]
      let best =
        busiest.map {
          "\($0.date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day())) (\($0.plays.formatted()))"
        } ?? "–"
      lines.append(
        "| \(name) | \(days.filter { $0.plays > 0 }.count) of \(days.count) | \(days.reduce(0) { $0 + $1.plays }.formatted()) | \(best) |"
      )
    }
    let busiest = year.days.filter { $0.plays > 0 }
      .sorted { ($1.plays, $0.date) < ($0.plays, $1.date) }.prefix(10)
    if !busiest.isEmpty {
      lines.append("")
      lines.append("The busiest days:")
      lines.append("")
      for day in busiest {
        lines.append(
          "- \(YearCalendar.dayName(day.date, timeZone: timeZone, locale: locale)): \(day.plays.formatted()) plays"
        )
      }
    }
    lines.append("")
    lines.append(contentsOf: year.notes(timeZone: timeZone, locale: locale).map { "- \($0)" })
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == YearCalendarMarkdown {
  public static func markdown(timeZone: TimeZone, locale: Locale = .current)
    -> YearCalendarMarkdown
  {
    YearCalendarMarkdown(timeZone: timeZone, locale: locale)
  }
}

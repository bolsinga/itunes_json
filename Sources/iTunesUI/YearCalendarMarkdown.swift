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
struct YearCalendarMarkdown: FormatStyle, Sendable {
  var timeZone: TimeZone
  /// The language of the names of the months and days.
  var locale: Locale

  init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  func format(_ year: YearCalendar) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    calendar.locale = locale
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    let yearName = String(year.year)
    var lines = [
      "# "
        + String(
          localized: LocalizedStringResource(
            "Plays by day, \(yearName)", locale: locale, bundle: #bundle,
            comment: "The title of the plays of each day of a year. The variable is a year.")),
      "",
    ]
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(
        words(
          LocalizedStringResource(
            "Days with plays", bundle: #bundle,
            comment: "The heading of the column of how many days of a month have plays.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment: "The heading of the column of the plays in a table of months.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Busiest day", bundle: #bundle,
            comment: "The heading of the column of the day of a month with the most plays."))),
    ])
    let months = Dictionary(grouping: year.days) { calendar.component(.month, from: $0.date) }
    for month in months.keys.sorted() {
      let days = months[month] ?? []
      let busiest = days.filter { $0.totalPlays > 0 }.max {
        ($0.totalPlays, $1.date) < ($1.totalPlays, $0.date)
      }
      let best =
        busiest.map {
          let day = $0.date.formatted(
            Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day())
          let plays =
            year.isEstimated
            ? $0.totalPlays.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            : $0.plays.formatted(number)
          return String(
            localized: LocalizedStringResource(
              "\(day) (\(plays))", locale: locale, bundle: #bundle,
              comment:
                "The busiest day of a month and its plays, such as Jan 6 (7). The first variable is a day; the second is a number of plays."
            ))
        } ?? "–"
      let withPlays = days.filter { $0.totalPlays > 0 }.count.formatted(number)
      let dated = days.reduce(0) { $0 + $1.plays }
      let all = days.count.formatted(number)
      table.append([
        calendar.monthSymbols[month - 1],
        String(
          localized: LocalizedStringResource(
            "\(withPlays) of \(all)", locale: locale, bundle: #bundle,
            comment:
              "How many days of a month have plays, such as 2 of 31. The variables are numbers of days."
          )),
        year.isEstimated
          ? ReportWording.datedAndEstimated(
            dated: dated, estimated: days.reduce(0) { $0 + $1.estimatedPlays }, locale: locale)
          : dated.formatted(number), best,
      ])
    }
    lines += table.lines
    let busiest = year.days.filter { $0.totalPlays > 0 }
      .sorted { ($1.totalPlays, $0.date) < ($0.totalPlays, $1.date) }.prefix(10)
    if !busiest.isEmpty {
      lines += [
        "",
        words(
          LocalizedStringResource(
            "The busiest days:", bundle: #bundle,
            comment: "The heading of the list of the days of a year with the most plays.")),
        "",
      ]
      for day in busiest {
        let name = YearCalendar.dayName(day.date, timeZone: timeZone, locale: locale)
        let plays = YearCalendar.plays(of: day, locale: locale)
        lines.append(
          "- "
            + String(
              localized: LocalizedStringResource(
                "\(name): \(plays)", locale: locale, bundle: #bundle,
                comment:
                  "What VoiceOver reads for a day of the calendar. The first variable is the day, such as Thursday, November 20, 2025; the second is its plays, such as 42 plays."
              )))
      }
    }
    lines.append("")
    lines.append(contentsOf: year.notes(timeZone: timeZone, locale: locale).map { "- \($0)" })
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

extension FormatStyle where Self == YearCalendarMarkdown {
  static func markdown(timeZone: TimeZone, locale: Locale = .current)
    -> YearCalendarMarkdown
  {
    YearCalendarMarkdown(timeZone: timeZone, locale: locale)
  }
}

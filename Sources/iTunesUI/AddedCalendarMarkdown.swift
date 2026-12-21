//
//  AddedCalendarMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the songs added on the days of a year as a Markdown heading and a table with a row for
/// each month (the days that songs were added on, the songs, the albums and the busiest day), then
/// the days added in bulk and the notes, in the words and numbers of `locale`. A table of the days
/// would be 31 columns wide.
///
///     AddedCalendarMarkdown(timeZone: policy.timeZone).format(calendar)
public struct AddedCalendarMarkdown: FormatStyle, Sendable {
  public var timeZone: TimeZone
  public var locale: Locale

  public init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  public func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  public func format(_ year: AddedCalendar) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    calendar.locale = locale
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var lines = ["# \(year.title(locale: locale))", ""]
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(
        words(
          LocalizedStringResource(
            "Days with songs added", bundle: #bundle,
            comment: "The heading of the column of how many days of a month songs were added on.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Songs", bundle: #bundle,
            comment: "The heading of the column of the songs added in a month.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Albums", bundle: #bundle,
            comment: "The heading of the column of the albums added in a month.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Busiest day", bundle: #bundle,
            comment:
              "The heading of the column of the day of a month that the most songs were added on."
          ))),
    ])
    let months = Dictionary(grouping: year.days) { calendar.component(.month, from: $0.date) }
    for month in months.keys.sorted() {
      let days = months[month] ?? []
      let busiest = days.filter { $0.songs > 0 }.max { ($0.songs, $1.date) < ($1.songs, $0.date) }
      let best =
        busiest.map {
          let day = $0.date.formatted(
            Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day())
          let songs = $0.songs.formatted(number)
          return String(
            localized: LocalizedStringResource(
              "\(day) (\(songs))", locale: locale, bundle: #bundle,
              comment:
                "The busiest day of a month and its songs added, such as Jan 6 (7). The first variable is a day; the second is a number of songs."
            ))
        } ?? "–"
      let withSongs = days.filter { $0.songs > 0 }.count.formatted(number)
      let all = days.count.formatted(number)
      table.append([
        calendar.monthSymbols[month - 1],
        String(
          localized: LocalizedStringResource(
            "\(withSongs) of \(all)", locale: locale, bundle: #bundle,
            comment:
              "How many days of a month songs were added on, such as 2 of 31. The variables are numbers of days."
          )),
        days.reduce(0) { $0 + $1.songs }.formatted(number),
        days.reduce(0) { $0 + $1.albums }.formatted(number), best,
      ])
    }
    lines += table.lines
    let bulk = year.bulkDays
    if !bulk.isEmpty {
      lines += [
        "",
        words(
          LocalizedStringResource(
            "The days added in bulk:", bundle: #bundle,
            comment:
              "The heading of the list of the days of a year that songs were added in bulk on."
          )),
        "",
      ]
      for day in bulk {
        let name = YearCalendar.dayName(day.date, timeZone: timeZone, locale: locale)
        let songs = day.songs.formatted(.songs.locale(locale))
        lines.append(
          "- "
            + String(
              localized: LocalizedStringResource(
                "\(name): \(songs)", locale: locale, bundle: #bundle,
                comment:
                  "A day that songs were added in bulk on. The first variable is the day, such as Sunday, March 3, 2019; the second is a number of songs, such as 3,700 songs."
              )))
      }
    }
    lines.append("")
    lines += year.notes(timeZone: timeZone, locale: locale).map { "- \($0)" }
    if !bulk.isEmpty {
      lines.append("- \(AddedWording.bulkLegend(locale: locale))")
    }
    lines += AddedWording.calendarNotes(locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

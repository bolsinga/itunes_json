//
//  NewOrOldMonthsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of each month by whether their songs were added within the year before as a
/// Markdown heading, the share of the newest month, a table of the months, newest first, and the
/// notes, in the words and numbers of `locale`.
struct NewOrOldMonthsMarkdown: FormatStyle, Sendable {
  struct Input: Hashable, Sendable {
    var months: [MonthPlaysByAdded]
    /// The plays that have no time.
    var undated: Int
    /// The month that is not over.
    var partialMonth: Date?
  }

  var timeZone: TimeZone
  var locale: Locale

  init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ input: Input) -> String {
    var lines = ["# \(NewOrOldWording.title(locale: locale))"]
    if let headline = NewOrOldMonthsWording.headline(
      input.months, partialMonth: input.partialMonth, timeZone: timeZone, locale: locale)
    {
      lines += ["", headline]
    }
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months."))),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment:
              "The heading of the column of the plays of a month of songs that have a date added.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Within a Year", bundle: #bundle,
            comment:
              "The heading of the column of the share of the plays of a month of songs first added within the year before each play."
          )),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Longer Ago", bundle: #bundle,
            comment:
              "The heading of the column of the share of the plays of a month of songs first added more than a year before each play."
          )),
        alignment: .trailing),
    ])
    let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
      .locale(locale)
    for month in input.months.reversed() {
      let share = month.newShare
      table.append([
        NewOrOldMonthsWording.month(month.month, timeZone: timeZone, locale: locale),
        month.counted.formatted(.number.locale(locale)),
        share.map { $0.formatted(percent) } ?? "–",
        share.map { (1 - $0).formatted(percent) } ?? "–",
      ])
    }
    lines += [""] + table.lines + [""]
    lines.append("- \(NewOrOldMonthsWording.note(locale: locale))")
    lines += NewOrOldWording.leftOut(
      undated: input.undated, noDateAdded: input.months.reduce(0) { $0 + $1.noDateAdded },
      locale: locale
    ).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

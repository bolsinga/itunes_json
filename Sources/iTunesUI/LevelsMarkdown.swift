//
//  LevelsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// Formats the levels of the plays a month as a Markdown heading, the newest change, a table of
/// the levels, newest first, and the notes, in the words and numbers of `locale`.
struct LevelsMarkdown: FormatStyle, Sendable {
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

  func format(_ levels: ListeningLevels) -> String {
    var lines = ["# \(LevelsWording.title(of: levels, timeZone: timeZone, locale: locale))"]
    guard !levels.levels.isEmpty else {
      return (lines + ["", LevelsWording.unavailable(locale: locale)]).joined(separator: "\n")
    }
    if let headline = LevelsWording.headline(of: levels, timeZone: timeZone, locale: locale) {
      lines += ["", headline]
    }
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Months", bundle: #bundle,
            comment: "The heading of the column of the months of a level of the plays a month."))),
      .init(
        words(
          LocalizedStringResource(
            "Plays a Month", bundle: #bundle,
            comment: "The heading of the column of the plays a month of a level.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Change", bundle: #bundle,
            comment:
              "The heading of the column of how much a level of the plays a month rose or fell from the one before."
          )),
        alignment: .trailing),
    ])
    let change = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0))
      .sign(strategy: .always(includingZero: false)).locale(locale)
    for level in levels.levels.reversed() {
      table.append([
        LevelsWording.range(of: level, timeZone: timeZone, locale: locale),
        Int(level.perMonth.rounded()).formatted(.number.locale(locale)),
        level.change.map { ($0 - 1).formatted(change) } ?? "–",
      ])
    }
    lines += [""] + table.lines + [""]
    lines += LevelsWording.notes(locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

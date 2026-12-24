//
//  ChangesMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// Formats the artists or albums that were played more and less as a Markdown heading, a table for
/// each list, and the notes, in the words and numbers of `locale`.
///
///     ChangesMarkdown(limit: 10, timeZone: .current).format(changes)
struct ChangesMarkdown: FormatStyle, Sendable {
  /// How many of each list are in its table.
  var limit: Int
  /// The zone of the days of the windows.
  var timeZone: TimeZone
  var locale: Locale

  init(limit: Int, timeZone: TimeZone, locale: Locale = .current) {
    self.limit = limit
    self.timeZone = timeZone
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ changes: RisingAndFalling) -> String {
    var lines = ["# \(ChangesWording.title(of: changes, timeZone: timeZone, locale: locale))"]
    if let warning = ChangesWording.warning(for: changes, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    for rising in [true, false] {
      let list = rising ? changes.rising : changes.falling
      lines += ["", "## \(ChangesWording.heading(rising: rising, locale: locale))", ""]
      guard !list.isEmpty else {
        lines.append(ChangesWording.nothing(rising: rising, locale: locale))
        continue
      }
      var table = MarkdownTable(columns: [
        .init(MarkdownWords.place(locale: locale), alignment: .trailing),
        .init(MarkdownWords.name(locale: locale)),
        .init(
          words(
            LocalizedStringResource(
              "Before", bundle: #bundle,
              comment: "The heading of the column of the plays before, in a table of changes.")),
          alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Lately", bundle: #bundle,
              comment: "The heading of the column of the plays lately, in a table of changes.")),
          alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Change", bundle: #bundle,
              comment: "The heading of the column of the change in words, in a table of changes."))
        ),
      ])
      let plays = ApproximateCountFormatStyle(locale: locale)
      for (index, change) in list.prefix(limit).enumerated() {
        table.append([
          (index + 1).formatted(.number.locale(locale)),
          MarkdownWords.name(change.title, artist: change.artist, locale: locale),
          change.before.formatted(plays), change.lately.formatted(plays),
          ChangesWording.words(for: change, level: changes.level, locale: locale),
        ])
      }
      lines += table.lines
      if let more = ChangesWording.more(
        list.count - min(list.count, limit), rising: rising, locale: locale)
      {
        lines += ["", more]
      }
    }
    lines.append("")
    lines += ChangesWording.notes(for: changes, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

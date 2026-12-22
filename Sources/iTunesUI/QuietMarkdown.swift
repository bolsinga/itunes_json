//
//  QuietMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// Formats how long the albums are played before they go quiet as a Markdown heading, the
/// summaries, a table of the share still played and the notes, in the words and numbers of
/// `locale`.
///
///     QuietMarkdown(timeZone: .current).format(quiet)
struct QuietMarkdown: FormatStyle, Sendable {
  /// The zone of the months.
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

  func format(_ quiet: AlbumQuiet) -> String {
    var lines = ["# \(QuietWording.title(of: quiet, timeZone: timeZone, locale: locale))"]
    if let warning = QuietWording.warning(for: quiet, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    let summaries = quiet.curves.compactMap {
      QuietWording.summary(of: $0, level: quiet.level, locale: locale)
    }
    if !summaries.isEmpty {
      lines.append("")
      lines += summaries.map { "- \($0)" }
    }
    let rows = QuietWording.rows(of: quiet)
    if !rows.isEmpty {
      var table = MarkdownTable(
        columns: [.init(QuietWording.afterHeading(locale: locale), alignment: .trailing)]
          + quiet.curves.map {
            .init(QuietWording.name(of: $0, locale: locale), alignment: .trailing)
          })
      for months in rows {
        table.append(
          [months.formatted(.months.locale(locale))]
            + quiet.curves.map { QuietWording.cell($0, months: months, locale: locale) })
      }
      lines.append("")
      lines += table.lines
    }
    lines.append("")
    lines += QuietWording.notes(for: quiet, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }
}

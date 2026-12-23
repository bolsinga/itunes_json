//
//  DayEndsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// Formats the artists or albums that start and end a day as a Markdown heading, the summaries, a
/// table of each kind and the notes, in the words and numbers of `locale`.
///
///     DayEndsMarkdown(limit: 20, timeZone: .current).format(ends)
struct DayEndsMarkdown: FormatStyle, Sendable {
  /// How many are in each table.
  var limit: Int
  /// The zone of the days.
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

  func format(_ ends: DayEnds) -> String {
    var lines = ["# \(DayEndsWording.title(of: ends, timeZone: timeZone, locale: locale))"]
    if let warning = DayEndsWording.warning(for: ends, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    let summaries = DayEndsWording.summaries(of: ends, locale: locale)
    if !summaries.isEmpty {
      lines.append("")
      lines += summaries.map { "- \($0)" }
    }
    if ends.daysPlayed > 0 {
      for kind in DayEnds.Kind.allCases {
        lines += [
          "", "## \(words(DayEndsWording.name(of: kind)))", "",
          DayEndsWording.about(kind, subject: ends.subject, locale: locale),
        ]
        let items = ends.items(by: kind, limit: .max)
        guard !items.isEmpty else {
          lines += ["", DayEndsWording.noItems(locale: locale)]
          continue
        }
        var table = MarkdownTable(columns: [
          .init(MarkdownWords.place(locale: locale), alignment: .trailing),
          .init(MarkdownWords.name(locale: locale)),
          .init(
            words(
              LocalizedStringResource(
                "Days", bundle: #bundle,
                comment:
                  "The heading of the column of how many days an artist or album was played first, or last, in a table of what starts and ends a day."
              )), alignment: .trailing),
          .init(
            words(
              LocalizedStringResource(
                "Days Played", bundle: #bundle,
                comment:
                  "The heading of the column of how many days an artist or album was played at all, in a table of what starts and ends a day."
              )), alignment: .trailing),
          .init(
            words(
              LocalizedStringResource(
                "Against Chance", bundle: #bundle,
                comment:
                  "The heading of the column of how much more often an artist or album was played first, or last, than chance would have it, in a table of what starts and ends a day."
              ))),
        ])
        for (index, item) in items.prefix(limit).enumerated() {
          table.append([
            (index + 1).formatted(.number.locale(locale)),
            MarkdownWords.name(item.title, artist: item.artist, locale: locale),
            item.days(kind).formatted(.number.locale(locale)),
            item.daysPlayed.formatted(.number.locale(locale)),
            DayEndsWording.detail(of: item, kind: kind, locale: locale),
          ])
        }
        lines.append("")
        lines += table.lines
        if let more = DayEndsWording.more(
          items.count - min(items.count, limit), subject: ends.subject, locale: locale)
        {
          lines += ["", more]
        }
      }
    }
    lines.append("")
    lines += DayEndsWording.notes(for: ends, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    ReturnsWording.words(resource, locale: locale)
  }
}

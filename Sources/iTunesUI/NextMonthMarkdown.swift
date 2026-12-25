//
//  NextMonthMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// Formats the chances of a play in a month as a Markdown heading, how they did on the months
/// before, a table of the likeliest, a table of how often earlier chances came true and the notes,
/// in the words and numbers of `locale`.
///
///     NextMonthMarkdown(limit: 20, timeZone: .current).format(chances)
struct NextMonthMarkdown: FormatStyle, Sendable {
  /// How many are in the table.
  var limit: Int
  /// The zone of the months.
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

  func format(_ chances: MonthChances) -> String {
    var lines = ["# \(NextMonthWording.title(of: chances, timeZone: timeZone, locale: locale))"]
    guard chances.wins, !chances.items.isEmpty else {
      lines += ["", NextMonthWording.unavailable(for: chances, locale: locale)]
      return lines.joined(separator: "\n")
    }
    if let score = NextMonthWording.score(of: chances, locale: locale) {
      lines += ["", score]
    }
    var table = MarkdownTable(columns: [
      .init(MarkdownWords.place(locale: locale), alignment: .trailing),
      .init(MarkdownWords.name(locale: locale)),
      .init(
        words(
          LocalizedStringResource(
            "Chance", bundle: #bundle,
            comment:
              "The heading of the column of the chance that an artist or album is played in a month."
          )), alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Played", bundle: #bundle,
            comment:
              "The heading of the column of how often an artist or album was played in the months before a month."
          ))),
    ])
    for (index, item) in chances.items.prefix(limit).enumerated() {
      table.append([
        (index + 1).formatted(.number.locale(locale)),
        MarkdownWords.name(item.title, artist: item.artist, locale: locale),
        NextMonthWording.chance(item.chance, locale: locale),
        NextMonthWording.detail(of: item, timeZone: timeZone, locale: locale),
      ])
    }
    lines += [""] + table.lines
    if let more = DayEndsWording.more(
      chances.items.count - min(chances.items.count, limit), subject: chances.subject,
      locale: locale)
    {
      lines += ["", more]
    }
    if let bands = chances.score?.bands, !bands.isEmpty {
      var bandTable = MarkdownTable(columns: [
        .init(
          words(
            LocalizedStringResource(
              "Chances", bundle: #bundle,
              comment: "The heading of the column of the bands of chances given to earlier months."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Came True", bundle: #bundle,
              comment:
                "The heading of the column of how often the chances of a band came true on earlier months."
            ))),
      ])
      for band in bands {
        bandTable.append([
          NextMonthWording.name(of: band, locale: locale),
          NextMonthWording.result(of: band, locale: locale),
        ])
      }
      lines += ["", "## \(NextMonthWording.bandsHeading(locale: locale))", ""] + bandTable.lines
    }
    lines.append("")
    lines += NextMonthWording.notes(for: chances, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    ReturnsWording.words(resource, locale: locale)
  }
}

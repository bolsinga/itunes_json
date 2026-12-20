//
//  LongRunMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// Formats the artists or albums that you drifted away from and toward over the years as a Markdown
/// heading, a table for each list, and the notes, in the words and numbers of `locale`.
///
///     LongRunMarkdown(limit: 10, timeZone: .current).format(longRun)
public struct LongRunMarkdown: FormatStyle, Sendable {
  /// How many of each list are in its table.
  public var limit: Int
  /// The zone of the periods.
  public var timeZone: TimeZone
  public var locale: Locale

  public init(limit: Int, timeZone: TimeZone, locale: Locale = .current) {
    self.limit = limit
    self.timeZone = timeZone
    self.locale = locale
  }

  public func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  public func format(_ longRun: LongRun) -> String {
    var lines = ["# \(LongRunWording.title(of: longRun, timeZone: timeZone, locale: locale))"]
    if let warning = LongRunWording.warning(for: longRun, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    for growing in [false, true] {
      let list = growing ? longRun.growing : longRun.fading
      lines += ["", "## \(LongRunWording.heading(growing: growing, locale: locale))", ""]
      guard !list.isEmpty else {
        lines.append(
          LongRunWording.nothing(growing: growing, subject: longRun.subject, locale: locale))
        continue
      }
      var table = MarkdownTable(columns: [
        .init(MarkdownWords.place(locale: locale), alignment: .trailing),
        .init(MarkdownWords.name(locale: locale)),
        .init(
          words(
            LocalizedStringResource(
              "Plays", bundle: #bundle,
              comment: "The heading of the column of the plays, in a table of drift.")),
          alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "From", bundle: #bundle,
              comment:
                "The heading of the column of the years an artist or album was followed, in a table of drift."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Drift", bundle: #bundle,
              comment: "The heading of the column of the drift in words, in a table of drift."))),
      ])
      let plays = ApproximateCountFormatStyle(locale: locale)
      for (index, trend) in list.prefix(limit).enumerated() {
        table.append([
          (index + 1).formatted(.number.locale(locale)),
          MarkdownWords.name(trend.title, artist: trend.artist, locale: locale),
          trend.plays.formatted(plays),
          LongRunWording.span(
            from: trend.first, to: trend.last, timeZone: timeZone, locale: locale),
          LongRunWording.detail(
            for: trend, level: longRun.level, timeZone: timeZone, locale: locale),
        ])
      }
      lines += table.lines
      if let more = LongRunWording.more(
        list.count - min(list.count, limit), growing: growing, locale: locale)
      {
        lines += ["", more]
      }
    }
    lines.append("")
    lines += LongRunWording.notes(for: longRun, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

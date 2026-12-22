//
//  ReturnsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import iTunesArchive

/// Formats which albums are gone back to as a Markdown heading, a table of each kind and the
/// notes, in the words and numbers of `locale`.
///
///     ReturnsMarkdown(limit: 20, timeZone: .current).format(returns)
struct ReturnsMarkdown: FormatStyle, Sendable {
  /// How many albums are in each table.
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

  func format(_ returns: AlbumReturns) -> String {
    var lines = ["# \(ReturnsWording.title(of: returns, timeZone: timeZone, locale: locale))"]
    if let warning = ReturnsWording.warning(for: returns, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    if returns.window != nil {
      for kind in AlbumReturn.Kind.allCases {
        lines += [
          "", "## \(ReturnsWording.words(ReturnsWording.name(of: kind), locale: locale))", "",
          ReturnsWording.about(kind, locale: locale),
        ]
        if kind == .comesBack, let typical = ReturnsWording.typical(of: returns, locale: locale) {
          lines += ["", typical]
        }
        let albums = returns.albums(kind)
        guard !albums.isEmpty else { continue }
        var table = MarkdownTable(columns: [
          .init(MarkdownWords.place(locale: locale), alignment: .trailing),
          .init(MarkdownWords.name(locale: locale)),
          .init(
            words(
              LocalizedStringResource(
                "Plays", bundle: #bundle,
                comment: "The heading of the column of the plays, in a table of fading albums.")),
            alignment: .trailing),
          .init(
            words(
              LocalizedStringResource(
                "Since", bundle: #bundle,
                comment:
                  "The heading of the column of the month an album is followed from, in a table of albums that are gone back to."
              ))),
          .init(
            words(
              LocalizedStringResource(
                "Runs", bundle: #bundle,
                comment:
                  "The heading of the column of how an album's runs of heavy listening went, in a table of albums that are gone back to."
              ))),
          .init(
            words(
              LocalizedStringResource(
                "Lately", bundle: #bundle,
                comment:
                  "The heading of the column of an album's latest run or how long it has been quiet, in a table of albums that are gone back to."
              ))),
        ])
        let plays = ApproximateCountFormatStyle(locale: locale)
        for (index, album) in albums.prefix(limit).enumerated() {
          table.append([
            (index + 1).formatted(.number.locale(locale)),
            MarkdownWords.name(album.title, artist: album.artist, locale: locale),
            album.plays.formatted(plays),
            ReturnsWording.month(album.from, timeZone: timeZone, locale: locale),
            ReturnsWording.headline(of: album, timeZone: timeZone, locale: locale),
            ReturnsWording.detail(of: album, timeZone: timeZone, locale: locale) ?? "",
          ])
        }
        lines.append("")
        lines += table.lines
        if let more = ReturnsWording.more(albums.count - min(albums.count, limit), locale: locale) {
          lines += ["", more]
        }
      }
    }
    lines.append("")
    lines += ReturnsWording.notes(for: returns, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    ReturnsWording.words(resource, locale: locale)
  }
}

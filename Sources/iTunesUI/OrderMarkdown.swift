//
//  OrderMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// Formats which albums are played in order as a Markdown heading, the summaries, a table of each
/// kind and the notes, in the words and numbers of `locale`.
///
///     OrderMarkdown(limit: 20, timeZone: .current).format(order)
struct OrderMarkdown: FormatStyle, Sendable {
  /// How many albums are in each table.
  var limit: Int
  /// The zone of the days and the dates.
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

  func format(_ order: AlbumOrder) -> String {
    var lines = ["# \(OrderWording.title(of: order, timeZone: timeZone, locale: locale))"]
    if let warning = OrderWording.warning(for: order, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    let summaries = OrderWording.summaries(of: order, locale: locale)
    if !summaries.isEmpty {
      lines.append("")
      lines += summaries.map { "- \($0)" }
    }
    if order.runs > 0 {
      for kind in AlbumOrder.Kind.allCases {
        lines += [
          "", "## \(words(OrderWording.name(of: kind)))", "",
          OrderWording.about(kind, locale: locale),
        ]
        let albums = order.albums(by: kind, limit: .max)
        guard !albums.isEmpty else { continue }
        var table = MarkdownTable(columns: [
          .init(MarkdownWords.place(locale: locale), alignment: .trailing),
          .init(MarkdownWords.name(locale: locale)),
          .init(
            words(
              LocalizedStringResource(
                "Runs", bundle: #bundle,
                comment:
                  "The heading of the column of how many runs an album has, in a table of albums played in order. A run is songs of one album played one after another."
              )), alignment: .trailing),
          .init(words(OrderWording.name(of: .inOrder)), alignment: .trailing),
          .init(words(OrderWording.name(of: .shuffled)), alignment: .trailing),
          .init(words(OrderWording.name(of: .whole)), alignment: .trailing),
          .init(
            words(
              LocalizedStringResource(
                "Latest", bundle: #bundle,
                comment:
                  "The heading of the column of the date of an album's latest run, in a table of albums played in order."
              ))),
        ])
        for (index, album) in albums.prefix(limit).enumerated() {
          table.append([
            (index + 1).formatted(.number.locale(locale)),
            MarkdownWords.name(album.title, artist: album.artist, locale: locale),
            album.runs.formatted(.number.locale(locale)),
            OrderWording.share(album.inOrderShare, locale: locale),
            OrderWording.share(album.shuffledShare, locale: locale),
            album.whole.formatted(.number.locale(locale)),
            album.latest.formatted(
              Date.FormatStyle(
                date: .abbreviated, time: .omitted, locale: locale, timeZone: timeZone)
            ),
          ])
        }
        lines.append("")
        lines += table.lines
        if let more = FadingWording.more(albums.count - min(albums.count, limit), locale: locale) {
          lines += ["", more]
        }
      }
    }
    lines.append("")
    lines += OrderWording.notes(for: order, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    ReturnsWording.words(resource, locale: locale)
  }
}

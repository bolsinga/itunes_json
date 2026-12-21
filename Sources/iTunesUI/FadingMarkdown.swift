//
//  FadingMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import iTunesArchive

/// Formats how fast the albums fade as a Markdown heading, a table and the notes, in the words and
/// numbers of `locale`.
///
///     FadingMarkdown(limit: 20, timeZone: .current).format(fading)
public struct FadingMarkdown: FormatStyle, Sendable {
  /// How many albums are in the table.
  public var limit: Int
  /// The zone of the months.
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

  public func format(_ fading: AlbumFading) -> String {
    var lines = ["# \(FadingWording.title(of: fading, timeZone: timeZone, locale: locale))"]
    if let warning = FadingWording.warning(for: fading, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    if let typical = FadingWording.typical(of: fading, locale: locale) {
      lines += ["", typical]
    }
    if !fading.albums.isEmpty {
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
              "Added", bundle: #bundle,
              comment:
                "The heading of the column of the month an album was added, in a table of fading albums."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Half-Life", bundle: #bundle,
              comment:
                "The heading of the column of how long an album takes to fade halfway, in a table of fading albums."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Settles", bundle: #bundle,
              comment:
                "The heading of the column of where an album's share of the listening settles, in a table of fading albums."
            ))),
      ])
      let plays = ApproximateCountFormatStyle(locale: locale)
      for (index, album) in fading.albums.prefix(limit).enumerated() {
        table.append([
          (index + 1).formatted(.number.locale(locale)),
          MarkdownWords.name(album.title, artist: album.artist, locale: locale),
          album.plays.formatted(plays),
          FadingWording.added(album, timeZone: timeZone, locale: locale),
          FadingWording.words(for: album, level: fading.level, locale: locale),
          FadingWording.settles(album, locale: locale),
        ])
      }
      lines.append("")
      lines += table.lines
      if let more = FadingWording.more(
        fading.albums.count - min(fading.albums.count, limit), locale: locale)
      {
        lines += ["", more]
      }
    }
    lines.append("")
    lines += FadingWording.notes(for: fading, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

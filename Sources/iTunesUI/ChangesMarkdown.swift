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
public struct ChangesMarkdown: FormatStyle, Sendable {
  /// How many of each list are in its table.
  public var limit: Int
  /// The zone of the days of the windows.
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

  public func format(_ changes: RisingAndFalling) -> String {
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

/// Words that the Markdown of several reports shares.
enum MarkdownWords {
  /// "#", the heading of the column of the places.
  static func place(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "#", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the places in a table, 1, 2 and so on."))
  }

  /// "Name", the heading of the column of the names.
  static func name(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "Name", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the names of artists or albums in a table."))
  }

  /// "Title (Artist)", or the title alone.
  static func name(_ title: String, artist: String?, locale: Locale) -> String {
    guard let artist else { return title }
    return String(
      localized: LocalizedStringResource(
        "\(title) (\(artist))", locale: locale, bundle: #bundle,
        comment:
          "An album and its artist in a table. The first variable is the album; the second is the artist."
      ))
  }
}

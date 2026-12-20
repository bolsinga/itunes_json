//
//  DatesMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import iTunesArchive

/// Formats what was played on a date in each year as a Markdown heading, and a table for each year.
///
///     years.formatted(.markdown(title: "On this date, December 6"))
public struct DatesMarkdown: FormatStyle, Sendable {
  public var title: String
  public var locale: Locale

  public init(title: String, locale: Locale = .current) {
    self.title = title
    self.locale = locale
  }

  public func format(_ years: [DatePlays]) -> String {
    var lines = ["# \(title)"]
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    for year in years.reversed() {
      lines += ["", "## \(year.year)", ""]
      if year.items.isEmpty {
        lines.append(
          String(
            localized: LocalizedStringResource(
              "No plays.", locale: locale, bundle: #bundle,
              comment: "What a year says when nothing was played on the date.")))
        continue
      }
      var table = MarkdownTable(columns: [
        .init(MarkdownWords.place(locale: locale), alignment: .trailing),
        .init(MarkdownWords.name(locale: locale)),
        .init(
          String(
            localized: LocalizedStringResource(
              "Plays", locale: locale, bundle: #bundle,
              comment: "The heading of the column of the plays in a table of a date.")),
          alignment: .trailing),
      ])
      for (index, item) in year.items.enumerated() {
        table.append([
          (index + 1).formatted(number),
          ReportWording.name(item.title, artist: item.artist, album: item.album, locale: locale),
          item.plays.formatted(number),
        ])
      }
      lines += table.lines
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == DatesMarkdown {
  public static func markdown(title: String, locale: Locale = .current) -> DatesMarkdown {
    DatesMarkdown(title: title, locale: locale)
  }
}

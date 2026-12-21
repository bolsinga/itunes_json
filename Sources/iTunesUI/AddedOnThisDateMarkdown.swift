//
//  AddedOnThisDateMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the songs added on a date in each year as a Markdown heading, and a heading and a table
/// of the albums for each year, newest first, then the notes, in the words and numbers of `locale`.
///
///     AddedOnThisDateMarkdown(date: date).format(years)
struct AddedOnThisDateMarkdown: FormatStyle, Sendable {
  var date: OnThisDate
  var locale: Locale

  init(date: OnThisDate, locale: Locale = .current) {
    self.date = date
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ years: [DateAdditions]) -> String {
    var lines = ["# \(AddedOnThisDateWording.title(date, locale: locale))", ""]
    guard !years.isEmpty else {
      lines.append(AddedOnThisDateWording.nothingAdded(locale: locale))
      return lines.joined(separator: "\n")
    }
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    for year in years.reversed() {
      lines += ["## \(AddedOnThisDateWording.heading(of: year, locale: locale))", ""]
      if year.bulk {
        lines += ["*\(AddedWording.inBulk(locale: locale))*", ""]
      }
      var table = MarkdownTable(columns: [
        .init(
          words(
            LocalizedStringResource(
              "Album", bundle: #bundle,
              comment: "The heading of the column of the albums in a table of the songs added."))),
        .init(
          words(
            LocalizedStringResource(
              "Songs", bundle: #bundle,
              comment: "The heading of the column of the songs added in a table of the albums.")),
          alignment: .trailing),
      ])
      for album in year.albums {
        table.append([
          ReportWording.name(album.title, artist: album.artist, album: nil, locale: locale),
          album.songs.formatted(number),
        ])
      }
      lines += table.lines
      if let shown = AddedOnThisDateWording.shown(of: year, locale: locale) {
        lines += ["", "*\(shown)*"]
      }
      lines.append("")
    }
    lines += AddedOnThisDateWording.notes(locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

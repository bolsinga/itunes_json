//
//  AddedMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the songs added each year as a Markdown heading, the note of this year so far, a table
/// of the years, newest first, and the notes, in the words and numbers of `locale`.
///
///     AddedMarkdown().format(AddedMarkdown.Input(years: years, soFar: soFar))
struct AddedMarkdown: FormatStyle, Sendable {
  struct Input: Hashable, Sendable {
    var years: [YearAdditions]
    var soFar: AdditionsSoFar?
    /// The songs that are no longer in the library.
    var gone: Int
    /// Whether they are left out, rather than counted.
    var inLibrary: Bool

    init(years: [YearAdditions], soFar: AdditionsSoFar?, gone: Int = 0, inLibrary: Bool = false) {
      self.years = years
      self.soFar = soFar
      self.gone = gone
      self.inLibrary = inLibrary
    }
  }

  var locale: Locale

  init(locale: Locale = .current) {
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ input: Input) -> String {
    var lines = ["# \(AddedWording.title(locale: locale))"]
    if let soFar = input.soFar {
      lines += ["", AddedWording.soFar(soFar, locale: locale)]
    }
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Year", bundle: #bundle, comment: "The heading of the column of the years."))),
      .init(
        words(
          LocalizedStringResource(
            "Songs", bundle: #bundle,
            comment: "The heading of the column of the songs added in a year.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "In Bulk", bundle: #bundle,
            comment: "The heading of the column of the songs of a year that were added in bulk.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Albums", bundle: #bundle,
            comment: "The heading of the column of the albums added in a year.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "New Artists", bundle: #bundle,
            comment:
              "The heading of the column of the artists whose first song was added in a year.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Music", bundle: #bundle,
            comment: "The heading of the column of how long the songs of a year play."))
      ),
    ])
    let number = IntegerFormatStyle<Int>(locale: locale)
    for year in input.years.reversed() {
      table.append([
        String(year.year), year.songs.formatted(number), year.bulkSongs.formatted(number),
        year.albums.formatted(number), year.newArtists.formatted(number),
        year.duration.formatted(.musicTime.locale(locale)),
      ])
    }
    lines += [""] + table.lines + [""]
    if input.years.contains(where: { $0.bulkSongs > 0 }) {
      lines.append("- \(AddedWording.bulkLegend(locale: locale))")
    }
    lines += AddedWording.notes(
      gone: input.gone, inLibrary: input.inLibrary, locale: locale
    ).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

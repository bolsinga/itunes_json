//
//  AddedMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the songs added each year as a Markdown heading, the note of this year so far, a table
/// of the years, newest first, and the notes.
///
///     AddedMarkdown().format(AddedMarkdown.Input(years: years, soFar: soFar))
public struct AddedMarkdown: FormatStyle, Sendable {
  public struct Input: Hashable, Sendable {
    public var years: [YearAdditions]
    public var soFar: AdditionsSoFar?

    public init(years: [YearAdditions], soFar: AdditionsSoFar?) {
      self.years = years
      self.soFar = soFar
    }
  }

  public var locale: Locale

  public init(locale: Locale = .current) {
    self.locale = locale
  }

  public func format(_ input: Input) -> String {
    var lines = ["# \(AddedWording.title)"]
    if let soFar = input.soFar {
      lines += ["", AddedWording.soFar(soFar)]
    }
    lines += [
      "", "| Year | Songs | In Bulk | Albums | New Artists | Music |",
      "|---|---:|---:|---:|---:|---|",
    ]
    for year in input.years.reversed() {
      let music = AddedWording.time(year.duration, locale: locale)
      lines.append(
        "| \(year.year) | \(year.songs.formatted()) | \(year.bulkSongs.formatted()) | \(year.albums.formatted()) | \(year.newArtists.formatted()) | \(music) |"
      )
    }
    lines.append("")
    if input.years.contains(where: { $0.bulkSongs > 0 }) {
      lines.append("- In Bulk: \(AddedWording.bulkLegend).")
    }
    lines += AddedWording.notes.map { "- \($0)" }
    return lines.joined(separator: "\n")
  }
}

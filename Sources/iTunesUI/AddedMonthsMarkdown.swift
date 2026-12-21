//
//  AddedMonthsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// Formats the songs added in each month of a year as a Markdown heading, the songs of the year, a
/// table of the months that have happened, and the notes, in the words and numbers of `locale`.
///
///     AddedMonthsMarkdown(timeZone: policy.timeZone).format(months)
public struct AddedMonthsMarkdown: FormatStyle, Sendable {
  public var timeZone: TimeZone
  public var locale: Locale

  public init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  public func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  public func format(_ months: AddedMonths) -> String {
    var lines = ["# \(months.title(locale: locale))", "", months.headline(locale: locale), ""]
    var table = MarkdownTable(columns: [
      .init(
        words(
          LocalizedStringResource(
            "Month", bundle: #bundle, comment: "The heading of the column of the months in a table."
          ))),
      .init(
        words(
          LocalizedStringResource(
            "Songs", bundle: #bundle,
            comment: "The heading of the column of the songs added in a month.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "In Bulk", bundle: #bundle,
            comment: "The heading of the column of the songs of a month that were added in bulk.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Albums", bundle: #bundle,
            comment: "The heading of the column of the albums added in a month.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "New Artists", bundle: #bundle,
            comment:
              "The heading of the column of the artists whose first song was added in a month.")),
        alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Music", bundle: #bundle,
            comment: "The heading of the column of how long the songs of a month play."))
      ),
    ])
    let number = IntegerFormatStyle<Int>(locale: locale)
    for month in months.pastMonths {
      table.append([
        AddedMonths.name(of: month, locale: locale), month.songs.formatted(number),
        month.bulkSongs.formatted(number), month.albums.formatted(number),
        month.newArtists.formatted(number), month.duration.formatted(.musicTime.locale(locale)),
      ])
    }
    lines += table.lines + [""]
    if months.months.contains(where: { $0.bulkSongs > 0 }) {
      lines.append("- \(AddedWording.bulkLegend(locale: locale))")
    }
    lines += months.notes(timeZone: timeZone, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

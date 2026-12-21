//
//  YearsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of each year as a Markdown heading and a table. It has no date.
///
///     years.formatted(.markdown(title: "Plays per year"))
public struct YearsMarkdown: FormatStyle, Sendable {
  public var title: String
  public var locale: Locale
  /// Whether the table has a column of the snapshots of each year.
  public var showsSnapshots: Bool
  /// The estimate of the plays that have no time, for each year. When it has years, the table
  /// has the plays that have a date and the estimated plays beside the plays.
  public var estimates: [Int: YearEstimate]

  public init(
    title: String, locale: Locale = .current, showsSnapshots: Bool = true,
    estimates: [Int: YearEstimate] = [:]
  ) {
    self.title = title
    self.locale = locale
    self.showsSnapshots = showsSnapshots
    self.estimates = estimates
  }

  public func format(_ years: [YearPlays]) -> String {
    var lines = ["# \(title)"]
    guard !years.isEmpty else { return lines[0] }
    let estimated = !estimates.isEmpty
    var columns: [MarkdownTable.Column] = [
      .init(
        words(
          LocalizedStringResource(
            "Year", bundle: #bundle, comment: "The heading of the column of the years in a table.")
        ), alignment: .trailing),
      .init(
        words(
          LocalizedStringResource(
            "Plays", bundle: #bundle,
            comment: "The heading of the column of the plays in a table of years.")),
        alignment: .trailing),
    ]
    if estimated {
      columns += [
        .init(
          words(
            LocalizedStringResource(
              "Dated", bundle: #bundle,
              comment:
                "The heading of the column of the plays that have a date in a table of years."
            )), alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Estimated", bundle: #bundle,
              comment: "The heading of the column of the estimated plays in a table of years.")),
          alignment: .trailing),
      ]
    }
    columns.append(
      .init(
        words(
          LocalizedStringResource(
            "Play time", bundle: #bundle,
            comment: "The heading of the column of the play time in a table of years.")),
        alignment: .trailing))
    if showsSnapshots {
      columns.append(
        .init(
          words(
            LocalizedStringResource(
              "Snapshots", bundle: #bundle,
              comment: "The heading of the column of the snapshots in a table of years.")),
          alignment: .trailing))
    }
    var table = MarkdownTable(columns: columns)
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    for year in years {
      var row = [String(year.year)]
      if let estimate = estimates[year.year] {
        row += [
          Int(estimate.totalPlays.rounded()).formatted(number),
          estimate.datedPlays.formatted(number),
          Int(estimate.estimatedPlays.rounded()).formatted(number),
          PlayTime.format(milliseconds: Int(estimate.totalPlayTime), locale: locale),
        ]
      } else if estimated {
        row += [
          year.plays.formatted(number), year.plays.formatted(number), 0.formatted(number),
          year.formattedPlayTime(locale: locale),
        ]
      } else {
        row += [year.plays.formatted(number), year.formattedPlayTime(locale: locale)]
      }
      if showsSnapshots { row.append(year.snapshots.formatted(number)) }
      table.append(row)
    }
    lines.append("")
    lines += table.lines
    if estimated {
      lines.append("")
      lines.append(
        words(
          LocalizedStringResource(
            "Estimated plays have no time: when a song is played more than once between two snapshots, Music keeps the time of only the last play. They are spread over the time since the snapshot before them or since the song was added, and are less sure for a year that has snapshots far apart.",
            bundle: #bundle, comment: "A note under the table of plays of each year.")))
    }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }
}

extension FormatStyle where Self == YearsMarkdown {
  public static func markdown(
    title: String, locale: Locale = .current, showsSnapshots: Bool = true,
    estimates: [Int: YearEstimate] = [:]
  ) -> YearsMarkdown {
    YearsMarkdown(
      title: title, locale: locale, showsSnapshots: showsSnapshots, estimates: estimates)
  }
}

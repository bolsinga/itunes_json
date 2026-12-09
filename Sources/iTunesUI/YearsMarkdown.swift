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
    var header =
      estimated
      ? "| Year | Plays | Dated | Estimated | Play time |" : "| Year | Plays | Play time |"
    var rule = estimated ? "|---:|---:|---:|---:|---:|" : "|---:|---:|---:|"
    if showsSnapshots {
      header += " Snapshots |"
      rule += "---:|"
    }
    lines.append("")
    lines.append(header)
    lines.append(rule)
    for year in years {
      var row: String
      if let estimate = estimates[year.year] {
        let total = Int(estimate.totalPlays.rounded())
        let others = Int(estimate.estimatedPlays.rounded())
        let time = PlayTime.format(milliseconds: Int(estimate.totalPlayTime), locale: locale)
        row = "| \(year.year) | \(total) | \(estimate.datedPlays) | \(others) | \(time) |"
      } else if estimated {
        row =
          "| \(year.year) | \(year.plays) | \(year.plays) | 0 | \(year.formattedPlayTime(locale: locale)) |"
      } else {
        row = "| \(year.year) | \(year.plays) | \(year.formattedPlayTime(locale: locale)) |"
      }
      lines.append(showsSnapshots ? "\(row) \(year.snapshots) |" : row)
    }
    if estimated {
      lines.append("")
      lines.append(
        "Estimated plays have no time. They are spread over the time since the snapshot before them or since the song was added, and are less sure for a year that has snapshots far apart."
      )
    }
    return lines.joined(separator: "\n")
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

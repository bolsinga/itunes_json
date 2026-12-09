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

  public init(title: String, locale: Locale = .current, showsSnapshots: Bool = true) {
    self.title = title
    self.locale = locale
    self.showsSnapshots = showsSnapshots
  }

  public func format(_ years: [YearPlays]) -> String {
    var lines = ["# \(title)"]
    if !years.isEmpty {
      lines.append("")
      lines.append(
        showsSnapshots ? "| Year | Plays | Play time | Snapshots |" : "| Year | Plays | Play time |"
      )
      lines.append(showsSnapshots ? "|---:|---:|---:|---:|" : "|---:|---:|---:|")
    }
    for year in years {
      let row = "| \(year.year) | \(year.plays) | \(year.formattedPlayTime(locale: locale)) |"
      lines.append(showsSnapshots ? "\(row) \(year.snapshots) |" : row)
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == YearsMarkdown {
  public static func markdown(
    title: String, locale: Locale = .current, showsSnapshots: Bool = true
  ) -> YearsMarkdown {
    YearsMarkdown(title: title, locale: locale, showsSnapshots: showsSnapshots)
  }
}

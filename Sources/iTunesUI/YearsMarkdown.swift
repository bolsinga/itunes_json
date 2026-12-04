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

  public init(title: String, locale: Locale = .current) {
    self.title = title
    self.locale = locale
  }

  public func format(_ years: [YearPlays]) -> String {
    var lines = ["# \(title)"]
    if !years.isEmpty {
      lines.append("")
      lines.append("| Year | Plays | Play time | Snapshots |")
      lines.append("|---:|---:|---:|---:|")
    }
    for year in years {
      lines.append(
        "| \(year.year) | \(year.plays) | \(year.formattedPlayTime(locale: locale)) | \(year.snapshots) |"
      )
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == YearsMarkdown {
  public static func markdown(title: String, locale: Locale = .current) -> YearsMarkdown {
    YearsMarkdown(title: title, locale: locale)
  }
}

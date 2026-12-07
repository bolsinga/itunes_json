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
    for year in years.reversed() {
      lines.append("")
      lines.append("## \(year.year)")
      lines.append("")
      if year.items.isEmpty {
        lines.append("No plays.")
        continue
      }
      lines.append("| Rank | Title | Plays |")
      lines.append("|---:|---|---:|")
      for (index, item) in year.items.enumerated() {
        let detail = [item.artist, item.album].compactMap { $0 }.joined(separator: " — ")
        let title = detail.isEmpty ? item.title : "\(item.title) (\(detail))"
        lines.append("| \(index + 1) | \(title) | \(item.plays) |")
      }
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == DatesMarkdown {
  public static func markdown(title: String, locale: Locale = .current) -> DatesMarkdown {
    DatesMarkdown(title: title, locale: locale)
  }
}

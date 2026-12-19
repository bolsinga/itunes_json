//
//  MonthsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import iTunesArchive

/// Formats the plays of the months of a year as a Markdown heading and a table, and says how many
/// plays are in no month.
///
///     year.formatted(.markdown())
public struct MonthsMarkdown: FormatStyle, Sendable {
  public var locale: Locale

  public init(locale: Locale = .current) {
    self.locale = locale
  }

  public func format(_ year: YearMonths) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    var lines = ["# Plays by month, \(year.year)", ""]
    if year.isEstimated {
      lines += ["| Month | Plays | Dated | Estimated |", "|---|---:|---:|---:|"]
      for month in year.months {
        lines.append(
          "| \(calendar.monthSymbols[month.month - 1]) | \(Int(month.totalPlays.rounded())) | \(month.plays) | \(Int(month.estimatedPlays.rounded())) |"
        )
      }
      lines.append("")
      lines.append(
        "\(year.datedPlays) plays have a time. The others are an estimate of \(Int(year.estimatedPlays.rounded())) plays, spread evenly over the time since the snapshot before them or since the song was added, so a month of a year with snapshots far apart is the model and not what was played."
      )
      return lines.joined(separator: "\n")
    }
    lines += ["| Month | Plays |", "|---|---:|"]
    for month in year.months {
      lines.append("| \(calendar.monthSymbols[month.month - 1]) | \(month.plays) |")
    }
    lines.append("")
    lines.append(
      "\(year.datedPlays) plays have a time. \(year.undated) more are in no month, because Music does not say when they were played."
    )
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == MonthsMarkdown {
  public static func markdown(locale: Locale = .current) -> MonthsMarkdown {
    MonthsMarkdown(locale: locale)
  }
}

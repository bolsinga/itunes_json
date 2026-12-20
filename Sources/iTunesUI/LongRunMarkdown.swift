//
//  LongRunMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// Formats the artists or albums that you drifted away from and toward over the years as a Markdown
/// heading, a table for each list, and the notes.
///
///     LongRunMarkdown(limit: 10, timeZone: .current).format(longRun)
public struct LongRunMarkdown: FormatStyle, Sendable {
  /// How many of each list are in its table.
  public var limit: Int
  /// The zone of the periods.
  public var timeZone: TimeZone

  public init(limit: Int, timeZone: TimeZone) {
    self.limit = limit
    self.timeZone = timeZone
  }

  public func format(_ longRun: LongRun) -> String {
    var lines = ["# \(LongRunWording.title(of: longRun, timeZone: timeZone))"]
    if let warning = LongRunWording.warning(for: longRun) {
      lines += ["", "**\(warning)**"]
    }
    for growing in [false, true] {
      let list = growing ? longRun.growing : longRun.fading
      lines += ["", "## \(LongRunWording.heading(growing: growing))", ""]
      guard !list.isEmpty else {
        lines.append(LongRunWording.nothing(growing: growing, subject: longRun.subject))
        continue
      }
      lines.append("| # | Name | Plays | From | Drift |")
      lines.append("|---:|---|---:|---|---|")
      for (index, trend) in list.prefix(limit).enumerated() {
        let name = trend.artist.map { "\(trend.title) (\($0))" } ?? trend.title
        let span = LongRunWording.span(from: trend.first, to: trend.last, timeZone: timeZone)
        lines.append(
          "| \(index + 1) | \(name) | \(ChangesWording.plays(trend.plays)) | \(span) | \(LongRunWording.detail(for: trend, level: longRun.level, timeZone: timeZone)) |"
        )
      }
      if let more = LongRunWording.more(list.count - min(list.count, limit), growing: growing) {
        lines += ["", more]
      }
    }
    lines.append("")
    lines += LongRunWording.notes(for: longRun).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }
}

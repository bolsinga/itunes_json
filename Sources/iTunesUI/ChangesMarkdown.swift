//
//  ChangesMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// Formats the artists or albums that were played more and less as a Markdown heading, a table for
/// each list, and the notes.
///
///     ChangesMarkdown(limit: 10, timeZone: .current).format(changes)
public struct ChangesMarkdown: FormatStyle, Sendable {
  /// How many of each list are in its table.
  public var limit: Int
  /// The zone of the days of the windows.
  public var timeZone: TimeZone

  public init(limit: Int, timeZone: TimeZone) {
    self.limit = limit
    self.timeZone = timeZone
  }

  public func format(_ changes: RisingAndFalling) -> String {
    var lines = ["# \(ChangesWording.title(of: changes, timeZone: timeZone))"]
    if let warning = ChangesWording.warning(for: changes) {
      lines += ["", "**\(warning)**"]
    }
    for rising in [true, false] {
      let list = rising ? changes.rising : changes.falling
      lines += ["", "## \(rising ? "Played more" : "Played less")", ""]
      guard !list.isEmpty else {
        lines.append(ChangesWording.nothing(rising: rising))
        continue
      }
      lines.append("| # | Name | Before | Lately | Change |")
      lines.append("|---:|---|---:|---:|---|")
      for (index, change) in list.prefix(limit).enumerated() {
        let name = change.artist.map { "\(change.title) (\($0))" } ?? change.title
        lines.append(
          "| \(index + 1) | \(name) | \(ChangesWording.plays(change.before)) | \(ChangesWording.plays(change.lately)) | \(ChangesWording.words(for: change, level: changes.level)) |"
        )
      }
      if let more = ChangesWording.more(list.count - min(list.count, limit), rising: rising) {
        lines += ["", more]
      }
    }
    lines.append("")
    lines += ChangesWording.notes(for: changes).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }
}

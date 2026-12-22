//
//  SessionsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// Formats the sessions as a Markdown heading, the summaries, a table of their lengths, a list of
/// the longest and the notes, in the words and numbers of `locale`.
///
///     SessionsMarkdown(timeZone: .current).format(sessions)
struct SessionsMarkdown: FormatStyle, Sendable {
  /// The zone of the days and of the starts of the sessions.
  var timeZone: TimeZone
  var locale: Locale

  init(timeZone: TimeZone, locale: Locale = .current) {
    self.timeZone = timeZone
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ sessions: ListeningSessions) -> String {
    var lines = ["# \(SessionsWording.title(of: sessions, timeZone: timeZone, locale: locale))"]
    if let warning = SessionsWording.warning(for: sessions, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    let summaries = SessionsWording.summaries(of: sessions, locale: locale)
    if !summaries.isEmpty {
      lines.append("")
      lines += summaries.map { "- \($0)" }
    }
    if sessions.sessions > 0 {
      var table = MarkdownTable(columns: [
        .init(SessionsWording.lengthHeading(locale: locale)),
        .init(SessionsWording.sessionsHeading(locale: locale), alignment: .trailing),
        .init(SessionsWording.shareHeading(locale: locale), alignment: .trailing),
      ])
      for bin in sessions.lengths {
        table.append([
          SessionsWording.name(of: bin, locale: locale),
          bin.sessions.formatted(.number.locale(locale)),
          SessionsWording.share(of: bin, in: sessions, locale: locale),
        ])
      }
      lines.append("")
      lines += table.lines
    }
    if !sessions.longest.isEmpty {
      lines += ["", "## \(SessionsWording.longestHeading(locale: locale))", ""]
      lines += sessions.longest.enumerated().map { index, session in
        "\(index + 1). \(SessionsWording.about(session, timeZone: timeZone, locale: locale))"
      }
    }
    lines.append("")
    lines += SessionsWording.notes(for: sessions, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }
}

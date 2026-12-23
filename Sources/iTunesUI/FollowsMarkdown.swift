//
//  FollowsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// Formats what follows what as a Markdown heading, the summaries, a table of the pairs and the
/// notes, in the words and numbers of `locale`.
///
///     FollowsMarkdown(limit: 20, timeZone: .current).format(follows)
struct FollowsMarkdown: FormatStyle, Sendable {
  /// How many pairs are in the table.
  var limit: Int
  /// The zone of the days.
  var timeZone: TimeZone
  var locale: Locale

  init(limit: Int, timeZone: TimeZone, locale: Locale = .current) {
    self.limit = limit
    self.timeZone = timeZone
    self.locale = locale
  }

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ follows: WhatFollows) -> String {
    var lines = ["# \(FollowsWording.title(of: follows, timeZone: timeZone, locale: locale))"]
    if let warning = FollowsWording.warning(for: follows, locale: locale) {
      lines += ["", "**\(warning)**"]
    }
    let summaries = FollowsWording.summaries(of: follows, locale: locale)
    if !summaries.isEmpty {
      lines.append("")
      lines += summaries.map { "- \($0)" }
    }
    if follows.pairs.isEmpty {
      lines += ["", FollowsWording.noPairs(locale: locale)]
    } else {
      var table = MarkdownTable(columns: [
        .init(MarkdownWords.place(locale: locale), alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "First", bundle: #bundle,
              comment:
                "The heading of the column of the artist or album played first, in a table of what follows what."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Next", bundle: #bundle,
              comment:
                "The heading of the column of the artist or album played right after, in a table of what follows what."
            ))),
        .init(
          words(
            LocalizedStringResource(
              "Times", bundle: #bundle,
              comment:
                "The heading of the column of how often a pair came up, in a table of what follows what."
            )), alignment: .trailing),
        .init(
          words(
            LocalizedStringResource(
              "Against Chance", bundle: #bundle,
              comment:
                "The heading of the column of how much more often a pair came up than chance would have it, in a table of what follows what."
            ))),
      ])
      for (index, pair) in follows.pairs.prefix(limit).enumerated() {
        table.append([
          (index + 1).formatted(.number.locale(locale)),
          MarkdownWords.name(pair.fromTitle, artist: pair.fromArtist, locale: locale),
          MarkdownWords.name(pair.toTitle, artist: pair.toArtist, locale: locale),
          pair.count.formatted(.number.locale(locale)),
          FollowsWording.detail(of: pair, locale: locale),
        ])
      }
      lines.append("")
      lines += table.lines
    }
    lines.append("")
    lines += FollowsWording.notes(for: follows, locale: locale).map { "- \($0)" }
    return lines.joined(separator: "\n")
  }

  /// The words of a resource in `locale`.
  private func words(_ resource: LocalizedStringResource) -> String {
    ReturnsWording.words(resource, locale: locale)
  }
}

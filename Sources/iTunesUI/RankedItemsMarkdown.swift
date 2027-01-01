//
//  RankedItemsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// Formats ranked items as a Markdown heading, an optional note, and a numbered list. It has no
/// date.
///
///     items.formatted(.markdown(title: "Top 25 artists of 2024"))
struct RankedItemsMarkdown: FormatStyle, Sendable {
  var title: String
  /// A paragraph under the title.
  var note: String?
  /// Whether `plays` is the times each album was played through, and not the plays of its songs.
  var playedThrough: Bool
  var locale: Locale

  init(title: String, note: String? = nil, playedThrough: Bool = false, locale: Locale = .current) {
    self.title = title
    self.note = note
    self.playedThrough = playedThrough
    self.locale = locale
  }

  func format(_ items: [RankedItem]) -> String {
    var lines = ["# \(title)"]
    if let note { lines += ["", note] }
    if !items.isEmpty { lines.append("") }
    for item in items {
      let name = [item.title, item.artist, item.album].compactMap { $0 }
        .formatted(.list(type: .and, width: .narrow).locale(locale))
      if playedThrough {
        let times = item.plays.formatted(.times.locale(locale))
        lines.append(
          String(
            localized: LocalizedStringResource(
              "\(item.rank). \(name) (played through \(times))", locale: locale, bundle: #bundle,
              comment:
                "A line of a list of the albums played through the most. The variables are the place, the album and its artist, and the times it was played through, such as 3 times."
            )))
        continue
      }
      let plays = item.plays.formatted(.plays.locale(locale))
      let time = item.formattedPlayTime(locale: locale)
      lines.append(
        String(
          localized: LocalizedStringResource(
            "\(item.rank). \(name) (\(plays), \(time))", locale: locale, bundle: #bundle,
            comment:
              "A line of a list of the most played. The variables are the place, the name, the plays (such as 120 plays) and the play time."
          )))
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == RankedItemsMarkdown {
  static func markdown(
    title: String, note: String? = nil, playedThrough: Bool = false, locale: Locale = .current
  ) -> RankedItemsMarkdown {
    RankedItemsMarkdown(title: title, note: note, playedThrough: playedThrough, locale: locale)
  }
}

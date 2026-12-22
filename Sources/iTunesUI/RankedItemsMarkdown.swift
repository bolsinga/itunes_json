//
//  RankedItemsMarkdown.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// Formats ranked items as a Markdown heading and a numbered list. It has no date.
///
///     items.formatted(.markdown(title: "Top 25 artists of 2024"))
struct RankedItemsMarkdown: FormatStyle, Sendable {
  var title: String
  var locale: Locale

  init(title: String, locale: Locale = .current) {
    self.title = title
    self.locale = locale
  }

  func format(_ items: [RankedItem]) -> String {
    var lines = ["# \(title)"]
    if !items.isEmpty { lines.append("") }
    for item in items {
      let name = [item.title, item.artist, item.album].compactMap { $0 }
        .formatted(.list(type: .and, width: .narrow).locale(locale))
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
  static func markdown(title: String, locale: Locale = .current) -> RankedItemsMarkdown {
    RankedItemsMarkdown(title: title, locale: locale)
  }
}

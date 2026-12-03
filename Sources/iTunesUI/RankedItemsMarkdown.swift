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
public struct RankedItemsMarkdown: FormatStyle, Sendable {
  public var title: String

  public init(title: String) {
    self.title = title
  }

  public func format(_ items: [RankedItem]) -> String {
    var lines = ["# \(title)"]
    if !items.isEmpty { lines.append("") }
    for item in items {
      let name = [item.title, item.artist, item.album].compactMap { $0 }.joined(separator: ", ")
      lines.append("\(item.rank). \(name) (\(item.plays) \(item.plays == 1 ? "play" : "plays"))")
    }
    return lines.joined(separator: "\n")
  }
}

extension FormatStyle where Self == RankedItemsMarkdown {
  public static func markdown(title: String) -> RankedItemsMarkdown {
    RankedItemsMarkdown(title: title)
  }
}

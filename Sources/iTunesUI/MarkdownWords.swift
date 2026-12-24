//
//  MarkdownWords.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// Words that the Markdown of several reports shares.
enum MarkdownWords {
  /// "#", the heading of the column of the places.
  static func place(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "#", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the places in a table, 1, 2 and so on."))
  }

  /// "Name", the heading of the column of the names.
  static func name(locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "Name", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the names of artists or albums in a table."))
  }

  /// "Title (Artist)", or the title alone.
  static func name(_ title: String, artist: String?, locale: Locale) -> String {
    guard let artist else { return title }
    return String(
      localized: LocalizedStringResource(
        "\(title) (\(artist))", locale: locale, bundle: #bundle,
        comment:
          "An album and its artist in a table. The first variable is the album; the second is the artist."
      ))
  }
}

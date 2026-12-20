//
//  RowWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The words of a numbered row of an artist or an album, which several reports share.
enum RowWording {
  /// "3.", the place of a row.
  static func place(_ place: Int, locale: Locale) -> String {
    String(
      localized: LocalizedStringResource(
        "\(place).", locale: locale, bundle: #bundle,
        comment: "The place of a row in a list, such as 3. The variable is a number."))
  }

  /// What VoiceOver reads as the name of a row: "3. Album, Artist" or "3. Artist".
  static func accessibilityLabel(place: Int, title: String, artist: String?, locale: Locale)
    -> String
  {
    guard let artist else {
      return String(
        localized: LocalizedStringResource(
          "\(place). \(title)", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a row. The first variable is its place; the second is a name."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "\(place). \(title), \(artist)", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a row of an album. The first variable is its place; the second is the album; the third is its artist."
      ))
  }
}

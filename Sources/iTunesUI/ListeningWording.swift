//
//  ListeningWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of a chart of a history, from the measure of the history that is shown and not of the
/// one asked for, so that a read that is not done yet never puts new words on old numbers. A
/// history of plays counts plays, and one of the songs added (RFC 0008, Step 7) counts songs.
struct ListeningWording: Equatable {
  let measure: ListeningMeasure
  var locale: Locale = .current

  /// What a bar or a cell counts: "Plays" or "Songs".
  var unit: String {
    switch measure {
    case .plays:
      String(
        localized: LocalizedStringResource(
          "Plays", locale: locale, bundle: #bundle,
          comment: "The label of the axis of a chart of the times that songs were played."))
    case .additions:
      String(
        localized: LocalizedStringResource(
          "Songs", locale: locale, bundle: #bundle,
          comment: "The label of the axis of a chart of the songs added to the library."))
    }
  }

  /// "1 play" or "3 plays", "1 song" or "3 songs".
  func count(_ number: Int) -> String {
    switch measure {
    case .plays: number.formatted(.plays.locale(locale))
    case .additions: number.formatted(.songs.locale(locale))
    }
  }

  /// The name of a chart of the years: "Plays each year" or "Songs added each year".
  var eachYear: String {
    switch measure {
    case .plays:
      String(
        localized: LocalizedStringResource(
          "Plays each year", locale: locale, bundle: #bundle,
          comment: "The title of a chart of the times that songs were played in each year."))
    case .additions:
      String(
        localized: LocalizedStringResource(
          "Songs added each year", locale: locale, bundle: #bundle,
          comment: "The title of a chart of the songs added to the library in each year."))
    }
  }
}

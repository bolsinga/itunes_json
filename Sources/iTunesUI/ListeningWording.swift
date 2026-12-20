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

  /// What a bar or a cell counts: "Plays" or "Songs".
  var unit: String {
    switch measure {
    case .plays: "Plays"
    case .additions: "Songs"
    }
  }

  /// "1 play" or "3 plays", "1 song" or "3 songs".
  func count(_ number: Int) -> String {
    let noun =
      switch measure {
      case .plays: number == 1 ? "play" : "plays"
      case .additions: number == 1 ? "song" : "songs"
      }
    return "\(number.formatted()) \(noun)"
  }

  /// The name of a chart of the years: "Plays each year" or "Songs added each year".
  var eachYear: String {
    switch measure {
    case .plays: "Plays each year"
    case .additions: "Songs added each year"
    }
  }
}

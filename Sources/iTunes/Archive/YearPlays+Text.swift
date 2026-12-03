//
//  YearPlays+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

extension YearPlays {
  /// The year, the plays and the play time.
  func text(locale: Locale = .current) -> String {
    "\(year): \(plays) play(s), \(formattedPlayTime(locale: locale))"
  }
}

//
//  YearPlays+Text.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

extension YearPlays {
  /// The year, the plays, the play time and the snapshots.
  func text(locale: Locale = .current) -> String {
    "\(year): \(plays) play(s), \(formattedPlayTime(locale: locale)), \(snapshots) snapshot(s)"
  }
}

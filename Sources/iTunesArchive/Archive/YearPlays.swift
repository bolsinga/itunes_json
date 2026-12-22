//
//  YearPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// The plays of one calendar year in the machine's time zone, and the snapshots of that year.
package struct YearPlays: Sendable, Hashable, Identifiable {
  package var year: Int
  package var plays: Int
  /// The milliseconds the songs were played, as for `RankedItem.playTime`.
  package var playTime: Int
  /// How many snapshots the archive applied in the year, by the date in their tags. Snapshots are
  /// what the plays are read from, so a year with few has its plays dated by few readings.
  package var snapshots: Int

  package var id: Int { year }

  package init(year: Int, plays: Int, playTime: Int, snapshots: Int = 0) {
    self.year = year
    self.plays = plays
    self.playTime = playTime
    self.snapshots = snapshots
  }

  package func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

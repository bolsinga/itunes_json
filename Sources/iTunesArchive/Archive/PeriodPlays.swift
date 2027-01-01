//
//  PeriodPlays.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// How often and for how long songs were played in a year or in one month of it.
package struct PeriodPlays: Sendable, Hashable, Codable {
  package var year: Int
  /// 1 for January to 12 for December, or nil for the whole year.
  package var month: Int?
  package var plays: Int
  /// The milliseconds the songs were played, as for `RankedItem.playTime`.
  package var playTime: Int

  package init(year: Int, month: Int? = nil, plays: Int, playTime: Int) {
    self.year = year
    self.month = month
    self.plays = plays
    self.playTime = playTime
  }

  /// The play time as hours and minutes, with the seconds left off. For example "1h 2m".
  package func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

//
//  PeriodTotals.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// The plays of all time, a year or a month: how many, for how long, and of how many artists.
package struct PeriodTotals: Sendable, Hashable {
  package var period: PlayPeriod
  package var plays: Int
  /// The milliseconds played, each play the current duration of its song.
  package var playTime: Int
  /// The artists with a play in the period.
  package var artists: Int

  package init(period: PlayPeriod, plays: Int, playTime: Int, artists: Int) {
    self.period = period
    self.plays = plays
    self.playTime = playTime
    self.artists = artists
  }

  /// The play time as hours and minutes, such as "7h 2m".
  package func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

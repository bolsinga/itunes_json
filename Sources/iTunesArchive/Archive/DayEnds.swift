//
//  DayEnds.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// The artists or albums that start and end a day (RFC 0008, Step 6). A session is of the day it
/// starts on, midnight to midnight in the time zone of the policy, so one that goes on past
/// midnight ends the day before.
package struct DayEnds: Sendable, Hashable {
  /// Which end of the day a list is of.
  package enum Kind: String, Sendable, Hashable, CaseIterable {
    case first
    case last
  }

  /// Artists or albums.
  package var subject: RankingSubject
  /// The days whose plays have times, or nil when there are none.
  package var window: DateInterval?
  /// The days in the window.
  package var days: Int
  /// Whether the gaps were split into sessions. Without sessions a day has no ends.
  package var split: Bool
  /// The days with a session.
  package var daysPlayed: Int
  /// The days whose first song has plays with no time, which may have been earlier that day, so
  /// that their first is not known.
  package var unsureFirsts: Int
  /// The days that started with the artist or album that ended the day before.
  package var pickedUp: Int
  /// The median time after midnight that the first song of a day started, and that the last song
  /// ended, in seconds, or nil with no days. The last can be more than a day, past midnight.
  package var firstStart: TimeInterval?
  package var lastEnd: TimeInterval?
  /// The artists or albums first or last on at least `ListeningHistory.dayEndMinimumDays` days.
  package var items: [DayEndItem]
  /// The share, 0 to 1, of the plays of the window that have no time of their own.
  package var undatedShare: Double

  package init(
    subject: RankingSubject, window: DateInterval?, days: Int = 0, split: Bool = false,
    daysPlayed: Int = 0, unsureFirsts: Int = 0, pickedUp: Int = 0,
    firstStart: TimeInterval? = nil, lastEnd: TimeInterval? = nil, items: [DayEndItem] = [],
    undatedShare: Double = 0
  ) {
    self.subject = subject
    self.window = window
    self.days = days
    self.split = split
    self.daysPlayed = daysPlayed
    self.unsureFirsts = unsureFirsts
    self.pickedUp = pickedUp
    self.firstStart = firstStart
    self.lastEnd = lastEnd
    self.items = items
    self.undatedShare = undatedShare
  }

  /// The `limit` artists or albums of `kind` on at least `ListeningHistory.dayEndMinimumDays` days
  /// and more often than chance, the most above chance first, and then by title.
  package func items(by kind: Kind, limit: Int) -> [DayEndItem] {
    let ranked = items.filter {
      $0.days(kind) >= ListeningHistory.dayEndMinimumDays
        && Double($0.days(kind)) > $0.expected(kind)
    }.sorted {
      let (left, right) = ($0.excess(kind), $1.excess(kind))
      if left != right { return left > right }
      if $0.title != $1.title { return $0.title < $1.title }
      return $0.id < $1.id
    }
    return Array(ranked.prefix(limit))
  }
}

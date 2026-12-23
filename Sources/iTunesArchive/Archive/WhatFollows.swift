//
//  WhatFollows.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// What artist or album tends to come right after another in a session (RFC 0008, Step 6).
package struct WhatFollows: Sendable, Hashable {
  /// Artists or albums.
  package var subject: RankingSubject
  /// The days whose plays have times, or nil when there are none.
  package var window: DateInterval?
  /// The days in the window.
  package var days: Int
  /// Whether the gaps were split into sessions. Without sessions nothing follows.
  package var split: Bool
  /// The songs followed by another, counted.
  package var steps: Int
  /// Those followed by the same artist or album.
  package var same: Int
  /// Of artists, those followed by another artist of the same album, as on a compilation. They
  /// are not changes, since the album chose who came next.
  package var withinAlbum: Int
  /// The changes to another artist or album after a pause between sessions.
  package var afterPause: Int
  /// The pairs played at least `ListeningHistory.followMinimumCount` times and more often than
  /// chance, the most above chance first.
  package var pairs: [FollowPair]
  /// The share, 0 to 1, of the plays of the window that have no time of their own.
  package var undatedShare: Double

  package init(
    subject: RankingSubject, window: DateInterval?, days: Int = 0, split: Bool = false,
    steps: Int = 0, same: Int = 0, withinAlbum: Int = 0, afterPause: Int = 0,
    pairs: [FollowPair] = [],
    undatedShare: Double = 0
  ) {
    self.subject = subject
    self.window = window
    self.days = days
    self.split = split
    self.steps = steps
    self.same = same
    self.withinAlbum = withinAlbum
    self.afterPause = afterPause
    self.pairs = pairs
    self.undatedShare = undatedShare
  }

  /// The steps to another artist or album, leaving out those inside one album.
  package var changes: Int { steps - same - withinAlbum }
}

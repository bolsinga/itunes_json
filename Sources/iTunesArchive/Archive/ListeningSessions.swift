//
//  ListeningSessions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// The gaps between songs, where a session ends, and the sessions of the days whose plays have
/// times (RFC 0008, Step 6).
package struct ListeningSessions: Sendable, Hashable {
  /// A bar of the gaps, on the logarithm of their seconds.
  package struct GapBin: Sendable, Hashable {
    /// The log of the seconds at its start and at its end.
    package var lower: Double
    package var upper: Double
    /// The gaps in it.
    package var count: Int
    /// The gaps that the groups of the fit expect in it.
    package var inside: Double
    package var between: Double

    package init(lower: Double, upper: Double, count: Int, inside: Double = 0, between: Double = 0)
    {
      self.lower = lower
      self.upper = upper
      self.count = count
      self.inside = inside
      self.between = between
    }
  }

  /// The sessions no longer than a length.
  package struct LengthBin: Sendable, Hashable {
    /// The most seconds of a session in it, or nil for the last, which has no end.
    package var upTo: TimeInterval?
    package var sessions: Int

    package init(upTo: TimeInterval?, sessions: Int) {
      self.upTo = upTo
      self.sessions = sessions
    }
  }

  /// The days whose plays have times, or nil when there are none.
  package var window: DateInterval?
  /// The days in the window.
  package var days: Int
  /// The days with a session.
  package var daysPlayed: Int
  /// The gaps that are fitted.
  package var gaps: Int
  /// The fit of the gaps, or nil when they do not make two groups.
  package var fit: SessionGapFit?
  /// The gaps, a bar for each step of the log of their seconds.
  package var bins: [GapBin]
  /// The sessions.
  package var sessions: Int
  /// The middle of the lengths, in seconds, and of the songs of the sessions.
  package var medianLength: TimeInterval?
  package var medianSongs: Int?
  /// The sessions by length, the shortest first.
  package var lengths: [LengthBin]
  /// The longest sessions, the longest first.
  package var longest: [ListeningSession]
  /// The share, 0 to 1, of the plays of the window that have no time of their own.
  package var undatedShare: Double

  package init(
    window: DateInterval?, days: Int = 0, daysPlayed: Int = 0, gaps: Int = 0,
    fit: SessionGapFit? = nil, bins: [GapBin] = [], sessions: Int = 0,
    medianLength: TimeInterval? = nil, medianSongs: Int? = nil, lengths: [LengthBin] = [],
    longest: [ListeningSession] = [], undatedShare: Double = 0
  ) {
    self.window = window
    self.days = days
    self.daysPlayed = daysPlayed
    self.gaps = gaps
    self.fit = fit
    self.bins = bins
    self.sessions = sessions
    self.medianLength = medianLength
    self.medianSongs = medianSongs
    self.lengths = lengths
    self.longest = longest
    self.undatedShare = undatedShare
  }
}

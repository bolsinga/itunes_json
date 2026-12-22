//
//  AlbumQuiet.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// How long the albums added during the history are played before they go quiet, for several
/// lengths of quiet (RFC 0008, Step 5).
package struct AlbumQuiet: Sendable, Hashable {
  /// The months that are counted, or nil when there are too few.
  package var window: DateInterval?
  /// The probability that a range holds its share.
  package var level: Double
  /// A curve for each length of quiet, the shortest first.
  package var curves: [QuietCurve]
  /// The albums added during the months and played after, which the curves follow.
  package var albums: Int
  /// The albums with plays that were added before the months, so whether they were already quiet
  /// is not seen.
  package var addedBefore: Int
  /// The albums added during the months that were never played in them.
  package var neverPlayed: Int
  /// The share, 0 to 1, of the plays of the albums followed that are estimated.
  package var estimatedShare: Double

  package init(
    window: DateInterval?, level: Double, curves: [QuietCurve] = [], albums: Int = 0,
    addedBefore: Int = 0, neverPlayed: Int = 0, estimatedShare: Double = 0
  ) {
    self.window = window
    self.level = level
    self.curves = curves
    self.albums = albums
    self.addedBefore = addedBefore
    self.neverPlayed = neverPlayed
    self.estimatedShare = estimatedShare
  }
}

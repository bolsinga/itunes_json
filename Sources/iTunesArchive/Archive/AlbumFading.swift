//
//  AlbumFading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// How fast the albums added during the history fade.
package struct AlbumFading: Sendable, Hashable {
  /// The months that are counted, or nil when there are none.
  package var window: DateInterval?
  /// The probability that a range holds its half-life.
  package var level: Double
  /// The middle half-life of the prior that the albums are fitted with, a typical album's.
  package var typicalHalfLife: Double?
  /// The share, 0 to 1, of the plays of the albums that are estimated.
  package var estimatedShare: Double
  /// The albums that are fitted, the most played first.
  package var albums: [AlbumFade]
  /// The albums with plays that were added before the months, so their start is not seen.
  package var addedBefore: Int
  /// The albums added during the months with too few months or plays to fit.
  package var tooFew: Int

  package init(
    window: DateInterval?, level: Double, typicalHalfLife: Double? = nil,
    estimatedShare: Double = 0, albums: [AlbumFade] = [], addedBefore: Int = 0, tooFew: Int = 0
  ) {
    self.window = window
    self.level = level
    self.typicalHalfLife = typicalHalfLife
    self.estimatedShare = estimatedShare
    self.albums = albums
    self.addedBefore = addedBefore
    self.tooFew = tooFew
  }
}

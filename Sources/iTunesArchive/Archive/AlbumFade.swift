//
//  AlbumFade.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// How fast an album fades after it is added (RFC 0008, Step 5).
package struct AlbumFade: Sendable, Hashable, Identifiable {
  /// The index of the album in the albums of the history.
  package var id: Int
  package var title: String
  /// For an album that is not a compilation.
  package var artist: String?
  /// When its first song was added.
  package var added: Date
  /// The months it is followed, from the month it was added.
  package var months: Int
  /// Its plays in them, dated and estimated.
  package var plays: Double
  /// The months for its share of the plays to fall halfway to its floor: the middle of its range.
  package var halfLife: Double
  /// The range of the half-life, which holds it with the probability of `AlbumFading.level`.
  package var range: ClosedRange<Double>
  /// Where it settles, as a share of where it started: the floor over the floor and the part that
  /// fades, at the middle half-life.
  package var settles: Double
  /// Its share of the plays of each month that it is followed, or nil for a month with no plays
  /// in the library.
  package var shares: [Double?]
  /// The share of the curve for the same months.
  package var fitted: [Double?]

  package init(
    id: Int, title: String, artist: String? = nil, added: Date, months: Int, plays: Double,
    halfLife: Double, range: ClosedRange<Double>, settles: Double, shares: [Double?] = [],
    fitted: [Double?] = []
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.added = added
    self.months = months
    self.plays = plays
    self.halfLife = halfLife
    self.range = range
    self.settles = settles
    self.shares = shares
    self.fitted = fitted
  }

  /// Whether the half-life is known: its range ends before the months the album is followed, since
  /// a half-life longer than that cannot be told from one that is longer still, and is within
  /// `ListeningHistory.fadeKnownSpread` times from end to end.
  package var isKnown: Bool {
    range.upperBound <= Double(months)
      && range.upperBound <= ListeningHistory.fadeKnownSpread * range.lowerBound
  }
}

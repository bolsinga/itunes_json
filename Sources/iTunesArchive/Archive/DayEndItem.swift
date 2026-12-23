//
//  DayEndItem.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// An artist or album that starts or ends days (RFC 0008, Step 6), and how often against chance.
package struct DayEndItem: Sendable, Hashable, Identifiable {
  /// The index in the history.
  package var id: Int
  package var title: String
  /// The artist of an album, or nil for an artist or a compilation.
  package var artist: String?
  /// The days it was played on.
  package var daysPlayed: Int
  /// The days it was first, of those whose first is known, and the days it was last.
  package var firsts: Int
  package var lasts: Int
  /// How often chance would have it first and last: on each day it was played, one over the
  /// number of artists or albums played that day.
  package var expectedFirsts: Double
  package var expectedLasts: Double

  package init(
    id: Int, title: String, artist: String? = nil, daysPlayed: Int, firsts: Int, lasts: Int,
    expectedFirsts: Double, expectedLasts: Double
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.daysPlayed = daysPlayed
    self.firsts = firsts
    self.lasts = lasts
    self.expectedFirsts = expectedFirsts
    self.expectedLasts = expectedLasts
  }

  /// The days it was at the end of `kind`.
  package func days(_ kind: DayEnds.Kind) -> Int {
    kind == .first ? firsts : lasts
  }

  /// How often chance would have it at the end of `kind`.
  package func expected(_ kind: DayEnds.Kind) -> Double {
    kind == .first ? expectedFirsts : expectedLasts
  }

  /// How many times as often as chance it was at the end of `kind`.
  package func lift(_ kind: DayEnds.Kind) -> Double {
    let expected = expected(kind)
    return expected > 0 ? Double(days(kind)) / expected : 0
  }

  /// How many days more than chance it was at the end of `kind`.
  func excess(_ kind: DayEnds.Kind) -> Double {
    Double(days(kind)) - expected(kind)
  }
}

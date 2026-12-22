//
//  SessionGapFit.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// The two groups of the gaps between songs (RFC 0008, Step 6): the short gaps inside a session
/// and the long ones between sessions, fitted as two normal groups on the logarithm of the seconds,
/// and where they cross.
package struct SessionGapFit: Sendable, Hashable {
  /// The mean and the deviation of the log of the seconds of the gaps inside a session, and the
  /// part of the gaps that are in it.
  package var insideMean: Double
  package var insideDeviation: Double
  package var insideWeight: Double
  /// The same, of the gaps between sessions.
  package var betweenMean: Double
  package var betweenDeviation: Double
  /// The log of the seconds where the two groups are equally likely.
  package var crossing: Double
  /// The part, 0 to 1, of the gaps on the wrong side of the crossing.
  package var overlap: Double

  package init(
    insideMean: Double, insideDeviation: Double, insideWeight: Double, betweenMean: Double,
    betweenDeviation: Double, crossing: Double, overlap: Double
  ) {
    self.insideMean = insideMean
    self.insideDeviation = insideDeviation
    self.insideWeight = insideWeight
    self.betweenMean = betweenMean
    self.betweenDeviation = betweenDeviation
    self.crossing = crossing
    self.overlap = overlap
  }

  /// The seconds of a typical gap inside a session: the middle of its group.
  package var typicalInside: TimeInterval { exp(insideMean) }
  /// The seconds of a typical gap between sessions.
  package var typicalBetween: TimeInterval { exp(betweenMean) }
  /// The seconds of the longest gap inside a session: a longer one ends it.
  package var limit: TimeInterval { exp(crossing) }

  /// The gaps that each group expects between the logs `lower` and `upper`, out of `count`.
  package func expected(from lower: Double, to upper: Double, count: Int) -> (
    inside: Double, between: Double
  ) {
    func part(_ mean: Double, _ deviation: Double) -> Double {
      let scale = deviation * 2.0.squareRoot()
      return 0.5 * (erfc((lower - mean) / scale) - erfc((upper - mean) / scale))
    }
    let total = Double(count)
    return (
      total * insideWeight * part(insideMean, insideDeviation),
      total * (1 - insideWeight) * part(betweenMean, betweenDeviation)
    )
  }
}

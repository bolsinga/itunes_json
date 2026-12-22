//
//  QuietCurve.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// How long the albums are played before they go quiet for a number of months (RFC 0008, Step 5):
/// the Kaplan–Meier share still played each month after they were added.
package struct QuietCurve: Sendable, Hashable, Identifiable {
  /// The share still played at the end of a month after the albums were added.
  package struct Point: Sendable, Hashable {
    /// The months since the month an album was added, from 0 for that month.
    package var months: Int
    /// The share, 0 to 1, of the albums that have not gone quiet.
    package var share: Double
    /// The range of the share, which holds it with the probability of `AlbumQuiet.level`.
    package var range: ClosedRange<Double>
    /// The albums still followed in the month.
    package var albums: Int

    package init(months: Int, share: Double, range: ClosedRange<Double>, albums: Int) {
      self.months = months
      self.share = share
      self.range = range
      self.albums = albums
    }
  }

  /// The months with no plays that make an album quiet.
  package var quietMonths: Int
  package var id: Int { quietMonths }
  /// The share each month, while enough albums are followed.
  package var points: [Point]
  /// The albums that went quiet.
  package var quiet: Int
  /// The months by which half of the albums went quiet, or nil when fewer than half did.
  package var median: Int?
  /// The range of the median. Its end is nil when the range does not end in the months.
  package var medianLower: Int?
  package var medianUpper: Int?

  package init(
    quietMonths: Int, points: [Point], quiet: Int, median: Int? = nil, medianLower: Int? = nil,
    medianUpper: Int? = nil
  ) {
    self.quietMonths = quietMonths
    self.points = points
    self.quiet = quiet
    self.median = median
    self.medianLower = medianLower
    self.medianUpper = medianUpper
  }

  /// The share still played `months` after the albums were added, or nil past the points.
  package func share(at months: Int) -> Point? {
    points.first { $0.months == months }
  }
}

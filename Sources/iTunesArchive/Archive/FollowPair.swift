//
//  FollowPair.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// An artist or album followed by another in a session (RFC 0008, Step 6), and how often.
package struct FollowPair: Sendable, Hashable, Identifiable {
  /// The indices in the history of the one played first and of the one played next.
  package var from: Int
  package var to: Int
  /// Their names, and the artists of albums, or nil for an artist or a compilation.
  package var fromTitle: String
  package var fromArtist: String?
  package var toTitle: String
  package var toArtist: String?
  /// How often `to` was played right after `from`.
  package var count: Int
  /// How often chance would have `to` right after `from`.
  package var expected: Double

  package init(
    from: Int, to: Int, fromTitle: String, fromArtist: String? = nil, toTitle: String,
    toArtist: String? = nil, count: Int, expected: Double
  ) {
    self.from = from
    self.to = to
    self.fromTitle = fromTitle
    self.fromArtist = fromArtist
    self.toTitle = toTitle
    self.toArtist = toArtist
    self.count = count
    self.expected = expected
  }

  package var id: String { "\(from)-\(to)" }

  /// How many times as often as chance.
  package var lift: Double { expected > 0 ? Double(count) / expected : 0 }
}

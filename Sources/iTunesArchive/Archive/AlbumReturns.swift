//
//  AlbumReturns.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// Which albums are gone back to again and again, which stay, and which peaked once and did not
/// come back (RFC 0008, Step 5).
package struct AlbumReturns: Sendable, Hashable {
  /// The months that are counted, or nil when there are too few.
  package var window: DateInterval?
  /// The share, 0 to 1, of the plays of the albums that are estimated.
  package var estimatedShare: Double
  /// The albums of each kind: those that come back with the most runs first, and the others the
  /// most played first.
  package var albums: [AlbumReturn.Kind: [AlbumReturn]]
  /// The months from the start of one run to the start of the next, the middle of them over the
  /// albums that come back, or nil when none do.
  package var typicalReturn: Double?
  /// The albums followed long enough that are of no kind: played now and then without a run, or
  /// with one run that is too recent to tell.
  package var others: Int
  /// The albums with plays that are followed for too few months.
  package var tooFew: Int

  package init(
    window: DateInterval?, estimatedShare: Double = 0,
    albums: [AlbumReturn.Kind: [AlbumReturn]] = [:], typicalReturn: Double? = nil,
    others: Int = 0, tooFew: Int = 0
  ) {
    self.window = window
    self.estimatedShare = estimatedShare
    self.albums = albums
    self.typicalReturn = typicalReturn
    self.others = others
    self.tooFew = tooFew
  }

  /// The albums of a kind, in their order.
  package func albums(_ kind: AlbumReturn.Kind) -> [AlbumReturn] { albums[kind] ?? [] }
}

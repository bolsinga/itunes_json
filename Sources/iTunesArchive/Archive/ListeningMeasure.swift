//
//  ListeningMeasure.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// What the rows of a `ListeningHistory` are (RFC 0008, Step 7).
package enum ListeningMeasure: String, Sendable, Hashable, CaseIterable {
  /// A row is plays of a song.
  case plays
  /// A row is a song that was added to the library, at the date it was added, with one play. The
  /// analyses of the plays work on it as they are, and count songs added.
  case additions
}

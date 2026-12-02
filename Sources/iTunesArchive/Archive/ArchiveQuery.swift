//
//  ArchiveQuery.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// A question to the archive: its SQL, its arguments and how its rows become a value. The SQL of a
/// query is checked against the real schema by the tests.
package protocol ArchiveQuery: Sendable {
  associatedtype Output: Sendable
  var sql: String { get }
  var arguments: [String: Database.Value] { get }
  func decode(_ rows: [Database.Row]) throws -> Output
}

extension ArchiveQuery {
  /// The songs that count: not the old songs that a successor replaced. The fold already writes a
  /// carried play under the successor, so counting the old song too would count it twice. Songs
  /// that Music no longer has count, because the archive keeps what it has seen.
  var currentSongs: String { "itunesid NOT IN (SELECT itunesid FROM successors)" }
}

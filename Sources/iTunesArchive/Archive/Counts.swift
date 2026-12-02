//
//  Counts.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package struct Counts: ArchiveQuery {
  package init() {}

  package var sql: String {
    """
    SELECT
      (SELECT COUNT(DISTINCT artistid) FROM songs WHERE \(currentSongs)) AS artists,
      (SELECT COUNT(*) FROM songs WHERE \(currentSongs)) AS songs,
      (SELECT COUNT(DISTINCT albumid) FROM songs WHERE \(currentSongs)) AS albums,
      (SELECT COALESCE(SUM(delta), 0) FROM plays WHERE \(currentSongs)) AS plays
    """
  }

  package var arguments: [String: Database.Value] { [:] }

  package func decode(_ rows: [Database.Row]) throws -> ArchiveCounts {
    guard let row = rows.first else { throw DatabaseError.missingColumn("artists") }
    return ArchiveCounts(
      artists: try row.int("artists"), songs: try row.int("songs"), albums: try row.int("albums"),
      plays: try row.int("plays"))
  }
}

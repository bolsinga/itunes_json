//
//  SnapshotsPerYear.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation

/// How many snapshots were applied in each year. A snapshot is in the year its tag is dated, which
/// is the day it was made, so there is no time zone. A snapshot whose tag has no date is not counted.
/// The archive keeps the count of each year (`snapshotyears`), not a row for each snapshot.
package struct SnapshotsPerYear: ArchiveQuery {
  package var sql: String {
    """
    SELECT year, snapshots FROM snapshotyears ORDER BY year
    """
  }

  package var arguments: [String: Database.Value] { [:] }

  /// The count of each year that has a snapshot.
  package func decode(_ rows: [Database.Row]) throws -> [Int: Int] {
    var counts: [Int: Int] = [:]
    for row in rows {
      counts[try row.int("year")] = try row.int("snapshots")
    }
    return counts
  }
}

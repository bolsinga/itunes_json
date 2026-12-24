//
//  ArchiveDifference.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/30/26.
//

import Foundation

/// How one table of an archive is different from the same table of a rebuild.
struct ArchiveDifference: Equatable, Sendable {
  let table: String
  /// The rows only the archive has.
  let onlyInArchive: Int
  /// The rows only the rebuild has.
  let onlyInRebuild: Int
  /// A few of those rows.
  let examples: [String]
}

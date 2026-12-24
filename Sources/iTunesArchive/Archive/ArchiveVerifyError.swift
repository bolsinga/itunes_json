//
//  ArchiveVerifyError.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/30/26.
//

import Foundation

struct ArchiveVerifyError: Error, CustomStringConvertible {
  let differences: [ArchiveDifference]

  var description: String {
    (["The archive is not equal to a rebuild."]
      + differences.flatMap { difference in
        [
          "\(difference.table): \(difference.onlyInArchive) row(s) only in the archive, \(difference.onlyInRebuild) only in the rebuild"
        ] + difference.examples.map { "  \($0)" }
      }).joined(separator: "\n")
  }

  init(
    differences: [ArchiveDifference]
  ) {
    self.differences = differences
  }
}

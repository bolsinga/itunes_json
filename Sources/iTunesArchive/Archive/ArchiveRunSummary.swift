//
//  ArchiveRunSummary.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// What a run did.
package struct ArchiveRunSummary: Equatable, Sendable {
  /// The snapshots this run applied.
  package let applied: Int
  /// The tag of the newest snapshot in the archive, if there is one.
  package let lastTag: String?
  /// How many findings the whole archive has, by code.
  package let findings: [String: Int]

  package init(applied: Int, lastTag: String?, findings: [String: Int]) {
    self.applied = applied
    self.lastTag = lastTag
    self.findings = findings
  }

  package var text: String {
    let counts = findings.sorted { $0.key < $1.key }.map { "  \($0.key): \($0.value)" }
    return
      (["Applied \(applied) snapshot(s). Last tag: \(lastTag ?? "none")."]
      + (counts.isEmpty ? ["No findings."] : ["Findings:"] + counts)).joined(separator: "\n")
  }
}

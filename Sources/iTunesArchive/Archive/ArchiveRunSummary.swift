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
  /// What the run noticed about Music's plays, one line each. See `ArchiveNotices`.
  package let notices: [String]

  package init(
    applied: Int, lastTag: String?, findings: [String: Int], notices: [String] = []
  ) {
    self.applied = applied
    self.lastTag = lastTag
    self.findings = findings
    self.notices = notices
  }

  package var text: String {
    let counts = findings.sorted { $0.key < $1.key }.map { "  \($0.key): \($0.value)" }
    return
      (["Applied \(applied) snapshot(s). Last tag: \(lastTag ?? "none")."]
      + (counts.isEmpty ? ["No findings."] : ["Findings:"] + counts)
      + (notices.isEmpty ? [] : ["Notices:"] + notices.map { "  \($0)" })).joined(separator: "\n")
  }
}

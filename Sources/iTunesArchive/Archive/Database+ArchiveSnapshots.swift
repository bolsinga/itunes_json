//
//  Database+ArchiveSnapshots.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

#if canImport(os)
  import os
#endif

extension Logger {
  fileprivate static let archiveEngine = Logger(category: "archiveEngine")
}

extension Database {
  /// Applies each snapshot, which are given in tag order and are all newer than what the archive
  /// has, in one transaction each. The state comes from the archive, so an empty archive is a
  /// rebuild and an archive that has snapshots is an update. A cancelled task stops between two
  /// snapshots, and throws `CancellationError`.
  package func archiveSnapshots(
    _ snapshots: some AsyncSequence<Tag<[Track]>, any Error> & Sendable,
    total: Int = 0,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in },
    isOrderedBefore: @escaping @Sendable (String, String) -> Bool = TagOrder.isOrderedBefore
  ) async throws -> ArchiveRunSummary {
    try prepareArchive()
    var state = try loadArchiveState()
    let rebuild = try archiveLastTag() == nil
    let lastFindingID =
      try execute(query: "SELECT COALESCE(MAX(id), 0) FROM findings", arguments: []).first?.first?
      .first?.value.integer ?? 0
    var applied = 0
    for try await snapshot in snapshots {
      try Task.checkCancellation()
      Logger.archiveEngine.info("\(snapshot.tag, privacy: .public)")
      do {
        try writeArchive(state.apply(snapshot), isOrderedBefore: isOrderedBefore)
      } catch {
        throw ArchiveRunError.cannotApply(tag: snapshot.tag, error: error)
      }
      applied += 1
      progress(ArchiveProgress(applied: applied, total: total))
    }
    return try archiveSummary(applied: applied, lastFindingID: lastFindingID, rebuild: rebuild)
  }

  /// Throws if SQLite finds the database to be damaged.
  package func checkIntegrity() throws {
    let results = try query("PRAGMA integrity_check").map { try $0.string("integrity_check") }
    guard results == ["ok"] else {
      throw ArchiveRunError.integrity(results.joined(separator: "; "))
    }
  }

  fileprivate func archiveSummary(applied: Int, lastFindingID: Int64, rebuild: Bool) throws
    -> ArchiveRunSummary
  {
    let counts =
      try execute(
        query: "SELECT code, COUNT(*) FROM findings GROUP BY code", arguments: []
      ).first ?? []
    var findings = [String: Int]()
    for row in counts {
      guard let code = row[0].value.string, let count = row[1].value.integer else { continue }
      findings[code] = Int(count)
    }
    return ArchiveRunSummary(
      applied: applied, lastTag: try archiveLastTag(), findings: findings,
      notices: try archiveNotices(after: lastFindingID, rebuild: rebuild).lines)
  }
}

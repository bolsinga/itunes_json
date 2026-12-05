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
  ///
  /// The changes of a snapshot are worked out in the caller's task, which is not the actor, while
  /// the transaction of the snapshot before it is written, and its album findings are worked out
  /// at the same time as each other and as the rest of it. At most one transaction is being
  /// written, so the transactions are in tag order, and what is in the archive is always the
  /// snapshots up to one tag. A run that fails or is cancelled has written every snapshot whose
  /// changes were handed to the actor, which can be the one after the one it stopped at.
  /// - Parameter beforeWrite: Called with the tag, before its transaction is written. For tests.
  @concurrent
  package func archiveSnapshots(
    _ snapshots: some AsyncSequence<Tag<[Track]>, any Error> & Sendable,
    total: Int = 0,
    progress: @escaping @Sendable (ArchiveProgress) -> Void = { _ in },
    isOrderedBefore: @escaping @Sendable (String, String) -> Bool = TagOrder.isOrderedBefore,
    beforeWrite: @escaping @Sendable (String) async -> Void = { _ in }
  ) async throws -> ArchiveRunSummary {
    try await prepareArchive()
    var state = try await loadArchiveState()
    let rebuild = try await archiveLastTag() == nil
    let lastFindingID =
      try await execute(query: "SELECT COALESCE(MAX(id), 0) FROM findings", arguments: []).first?
      .first?.first?.value.integer ?? 0
    let applied = try await withThrowingTaskGroup(of: Void.self) { group in
      var submitted = 0
      do {
        for try await snapshot in snapshots {
          try Task.checkCancellation()
          Logger.archiveEngine.info("\(snapshot.tag, privacy: .public)")
          let prepared = state.prepare(snapshot)
          // The album findings are of the tracks alone, so they are worked out while the state is
          // folded, which does not read them. They are put together in the order `apply` has.
          let tracks = prepared.reduction.tracks
          async let split = tracks.albumSplitFindings
          async let duplicates = tracks.duplicateTrackNumberFindings
          async let compilations = tracks.compilationFlagFindings
          async let discs = tracks.discNameFindings
          async let variants = tracks.albumTitleVariantFindings
          let folded = state.fold(prepared)
          let albumFindings = await split + duplicates + compilations + discs + variants
          let changes = state.finish(prepared, folded, albumFindings: albumFindings)
          // The transaction before this one is finished before the next is started.
          try await group.next()
          submitted += 1
          let number = submitted
          group.addTask {
            await beforeWrite(changes.tag)
            do {
              try await self.writeArchive(changes, isOrderedBefore: isOrderedBefore)
            } catch {
              throw ArchiveRunError.cannotApply(tag: changes.tag, error: error)
            }
            progress(ArchiveProgress(applied: number, total: total))
          }
        }
      } catch {
        // The transaction that is being written is of an earlier snapshot than the one that
        // failed, so if it failed too, its error is the first one.
        try await group.next()
        throw error
      }
      try await group.next()
      return submitted
    }
    return try await archiveSummary(
      applied: applied, lastFindingID: lastFindingID, rebuild: rebuild)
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

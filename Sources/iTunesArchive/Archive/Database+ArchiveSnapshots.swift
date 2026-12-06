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
  /// the transaction of the snapshot before it is written. What of the next snapshots does not
  /// read the state, which is the reduction of the music and the album findings, is staged a
  /// few ahead (`StagedSnapshot`), so the task only does what has to be done one snapshot at a
  /// time. At most one transaction is being written, so the transactions are in tag order, and
  /// what is in the archive is always the snapshots up to one tag. A run that fails or is
  /// cancelled has written every snapshot whose changes were handed to the actor, which can be
  /// the one after the one it stopped at.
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
      // What of the next snapshots does not read the state is done while this one is applied.
      var feed = StagedSnapshots(snapshots, ahead: 4, names: AlbumNameCache())
      defer { feed.cancel() }
      var releaser = SnapshotReleaser(limit: 4)
      do {
        while let staged = try await feed.next() {
          try Task.checkCancellation()
          Logger.archiveEngine.info("\(staged.tag, privacy: .public)")
          let prepared = state.prepare(staged)
          let folded = state.fold(prepared)
          let changes = state.finish(prepared, folded, albumFindings: prepared.albumFindings)
          // This thread gives up what is left of the snapshot, which is freed on another one.
          await releaser.release(
            SnapshotReleaser.Leftovers(staged: consume staged, prepared: consume prepared))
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
        await releaser.finish()
        try await group.next()
        throw error
      }
      await releaser.finish()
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

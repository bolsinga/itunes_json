//
//  SnapshotReleaser.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// Frees what is left of snapshots on other threads. What is left of a snapshot is the strings of
/// every track of it, and freeing them took more than all the rest of what the thread that applies
/// the snapshots does for it. The thread that applies them gives up its own references, so it is
/// not the one that frees. At most `limit` are being freed, so that a free that is slow, because
/// the processors are busy, holds back the snapshots and does not pile up.
struct SnapshotReleaser {
  /// What a snapshot leaves.
  struct Leftovers: Sendable {
    let staged: StagedSnapshot
    let prepared: ArchiveState.PreparedSnapshot
  }

  private var pending = [Task<Void, Never>]()
  private let limit: Int

  init(limit: Int) {
    self.limit = Swift.max(limit, 1)
  }

  mutating func release(_ leftovers: consuming Leftovers) async {
    pending.append(
      Task.detached(priority: .utility) { [leftovers] in withExtendedLifetime(leftovers) {} })
    if pending.count > limit { await pending.removeFirst().value }
  }

  /// Returns when everything that was given is freed.
  mutating func finish() async {
    for task in pending { await task.value }
    pending = []
  }
}

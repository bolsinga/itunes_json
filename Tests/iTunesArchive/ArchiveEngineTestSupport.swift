//
//  ArchiveEngineTestSupport.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// `Tag` alone is the one of Testing.
typealias Snapshot = iTunesArchive.Tag<[Track]>

struct SourceFailure: Error {}

actor Gate {
  private var isOpen = false
  private var waiters = [CheckedContinuation<Void, Never>]()

  var hasWaiters: Bool { !waiters.isEmpty }

  func wait() async {
    if isOpen { return }
    await withCheckedContinuation { waiters.append($0) }
  }

  func open() {
    isOpen = true
    for waiter in waiters { waiter.resume() }
    waiters = []
  }
}

actor Recorder {
  private(set) var values = [ArchiveProgress]()

  func add(_ value: ArchiveProgress) { values.append(value) }
}

/// The snapshots, and then what the sequence does.
struct Snapshots: AsyncSequence, Sendable {
  enum Ending: Sendable {
    case finish
    case fail
    /// Waits, until the task is cancelled.
    case hang
  }

  typealias Element = Snapshot

  var items: [Snapshot]
  var ending: Ending

  func makeAsyncIterator() -> Iterator { Iterator(items: items, ending: ending) }

  struct Iterator: AsyncIteratorProtocol {
    var items: [Snapshot]
    var ending: Ending

    mutating func next() async throws -> Snapshot? {
      if !items.isEmpty { return items.removeFirst() }
      switch ending {
      case .finish: return nil
      case .fail: throw SourceFailure()
      case .hang:
        try await Task.sleep(for: .seconds(60))
        return nil
      }
    }
  }
}

struct Source: ArchiveSnapshotSource {
  var all: [(String, [Track])]
  var ending = Snapshots.Ending.finish
  /// The source waits for this before it gives the snapshots.
  var gate: Gate?

  func snapshots(after tag: String?, through last: String?) async throws
    -> ArchivePlan<Snapshots>
  {
    await gate?.wait()
    let wanted = all.filter { snapshot in
      (tag.map { snapshot.0 > $0 } ?? true) && (last.map { snapshot.0 <= $0 } ?? true)
    }
    return ArchivePlan(
      total: wanted.count,
      snapshots: Snapshots(items: wanted.map { Snapshot(tag: $0.0, item: $0.1) }, ending: ending))
  }
}

/// Waits until `condition` is true.
func waitUntil(_ condition: () async -> Bool) async throws {
  for _ in 0..<500 {
    if await condition() { return }
    try await Task.sleep(for: .milliseconds(10))
  }
  Issue.record("Timed out waiting.")
}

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

/// A gate that holds what waits at it until it is opened.
actor Gate {
  private var isOpen = false
  private var waiters = [CheckedContinuation<Void, Never>]()
  private var arrivals = [CheckedContinuation<Void, Never>]()

  func wait() async {
    if isOpen { return }
    await withCheckedContinuation { continuation in
      waiters.append(continuation)
      for arrival in arrivals { arrival.resume() }
      arrivals = []
    }
  }

  /// Returns when something is waiting at the gate.
  func waitForWaiter() async {
    if !waiters.isEmpty { return }
    await withCheckedContinuation { arrivals.append($0) }
  }

  func open() {
    isOpen = true
    for waiter in waiters { waiter.resume() }
    waiters = []
  }
}

/// The progress of a run in the order it was reported. A test reads it once, with `wait(for:)`
/// when the run goes on, or `all()` when it is over.
struct ProgressEvents: Sendable {
  private let stream: AsyncStream<ArchiveProgress>
  private let continuation: AsyncStream<ArchiveProgress>.Continuation

  init() {
    (stream, continuation) = AsyncStream.makeStream()
  }

  /// For the `progress` of a run.
  var report: @Sendable (ArchiveProgress) -> Void {
    { [continuation] in continuation.yield($0) }
  }

  /// Returns when `count` values have been reported.
  func wait(for count: Int) async {
    var seen = 0
    guard count > 0 else { return }
    for await _ in stream {
      seen += 1
      if seen == count { return }
    }
  }

  /// Every value that was reported, once the run is over.
  func all() async -> [ArchiveProgress] {
    continuation.finish()
    var values = [ArchiveProgress]()
    for await value in stream { values.append(value) }
    return values
  }
}

/// Suspends until the task is cancelled, and then throws `CancellationError`.
func suspendUntilCancelled() async throws {
  let (stream, continuation) = AsyncStream<Never>.makeStream()
  defer { continuation.finish() }
  // An `AsyncStream` ends its iteration when the task is cancelled.
  for await _ in stream {}
  try Task.checkCancellation()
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
        try await suspendUntilCancelled()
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

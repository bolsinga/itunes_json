//
//  ArchivePipelineTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation
import Synchronization
import Testing

@testable import iTunesArchive

/// Counts what is in flight, and the most there ever was. It is read with a lock so that
/// `progress`, which is not `async`, can use it.
private final class InFlight: Sendable {
  private let counts = Mutex((running: 0, peak: 0))

  func start() {
    counts.withLock {
      $0.running += 1
      $0.peak = max($0.peak, $0.running)
    }
  }
  func stop() { counts.withLock { $0.running -= 1 } }
  var peak: Int { counts.withLock { $0.peak } }
  var running: Int { counts.withLock { $0.running } }
}

/// Snapshots that tell a test when the one after the last one it gave was asked for.
private struct SignalingSnapshots: AsyncSequence, Sendable {
  typealias Element = Snapshot

  var items: [Snapshot]
  /// Called with the number of snapshots that were asked for, as each is asked for.
  var asked: @Sendable (Int) -> Void

  func makeAsyncIterator() -> Iterator { Iterator(items: items, asked: asked) }

  struct Iterator: AsyncIteratorProtocol {
    var items: [Snapshot]
    var asked: @Sendable (Int) -> Void
    var count = 0

    mutating func next() async throws -> Snapshot? {
      count += 1
      asked(count)
      return items.isEmpty ? nil : items.removeFirst()
    }
  }
}

struct ArchivePipelineTests {
  private func track(id: UInt, playCount: Int? = nil, playDate: String? = nil) -> Track {
    Track(
      album: "Album", artist: "Artist", dateAdded: "2020-01-01T00:00:00Z", name: "Song \(id)",
      persistentID: id, playCount: playCount, playDateUTC: playDate, totalTime: 1000, trackCount: 2,
      trackNumber: 1, year: 2000)
  }

  private func snapshot(_ tag: String) -> Snapshot {
    Snapshot(tag: tag, item: [track(id: 1, playCount: 3, playDate: "2026-03-01T10:21:22Z")])
  }

  private func database() throws -> Database {
    try Database(context: Database.Context(storage: .memory, loggingToken: nil))
  }

  private static let first = "iTunes-V40-2026-01-01"
  private static let second = "iTunes-V40-2026-01-02"
  private static let third = "iTunes-V40-2026-01-03"
  private static let fourth = "iTunes-V40-2026-01-04"
  /// Older than the others, so writing it after them is refused.
  private static let old = "iTunes-V40-2025-12-01"

  @Test(.timeLimit(.minutes(1)))
  func theNextSnapshotIsAskedForWhileTheFirstIsBeingWritten() async throws {
    let db = try database()
    let held = Gate()
    let asked = ProgressEvents()
    let signals = AsyncStream<Int>.makeStream()
    let snapshots = SignalingSnapshots(
      items: [snapshot(Self.first), snapshot(Self.second)],
      asked: { signals.continuation.yield($0) })

    let run = Task {
      try await db.archiveSnapshots(
        snapshots, total: 2, progress: asked.report,
        beforeWrite: { tag in if tag == Self.first { await held.wait() } })
    }
    // The first write is held at the gate. A run that writes before it asks for the next
    // snapshot never gets to the second request, and this waits for it for ever.
    await held.waitForWaiter()
    for await count in signals.stream where count == 2 { break }
    #expect(try await db.archiveLastTag() == nil)

    await held.open()
    let summary = try await run.value
    #expect(summary.applied == 2)
    #expect(summary.lastTag == Self.second)
  }

  @Test func atMostOneWriteIsInFlight() async throws {
    let db = try database()
    let inFlight = InFlight()
    let tags = (1...20).map { "iTunes-V40-2026-02-\(String(format: "%02d", $0))" }
    let summary = try await db.archiveSnapshots(
      Snapshots(items: tags.map(snapshot), ending: .finish), total: tags.count,
      // `progress` is called after the write, in the task that wrote it, so a write is over
      // before the next one is started.
      progress: { _ in inFlight.stop() },
      beforeWrite: { _ in inFlight.start() })
    #expect(inFlight.peak == 1)
    #expect(inFlight.running == 0)
    #expect(summary.applied == tags.count)
    #expect(summary.lastTag == tags.last)
  }

  @Test func progressCountsTheWrittenSnapshotsToTheTotal() async throws {
    let db = try database()
    let events = ProgressEvents()
    _ = try await db.archiveSnapshots(
      Snapshots(
        items: [snapshot(Self.first), snapshot(Self.second), snapshot(Self.third)],
        ending: .finish),
      total: 3, progress: events.report)
    #expect(
      await events.all() == [
        ArchiveProgress(applied: 1, total: 3), ArchiveProgress(applied: 2, total: 3),
        ArchiveProgress(applied: 3, total: 3),
      ])
  }

  @Test func aSnapshotThatIsRefusedStopsTheRunAfterTheOnesBeforeIt() async throws {
    let db = try database()
    let events = ProgressEvents()
    await #expect {
      try await db.archiveSnapshots(
        Snapshots(
          items: [
            snapshot(Self.first), snapshot(Self.second), snapshot(Self.old),
            snapshot(Self.third), snapshot(Self.fourth),
          ], ending: .finish),
        total: 5, progress: events.report)
    } throws: { error in
      guard case ArchiveRunError.cannotApply(let tag, _) = error else { return false }
      return tag == Self.old
    }
    #expect(try await db.archiveLastTag() == Self.second)
    #expect(
      await events.all() == [
        ArchiveProgress(applied: 1, total: 5), ArchiveProgress(applied: 2, total: 5),
      ])
    // Nothing after the refused one was written.
    let rows = try await db.execute(query: "SELECT COUNT(*) FROM plays", arguments: [])
    #expect(rows.first?.first?.first?.value.integer == 1)
  }

  @Test func theWriteThatFailedIsReportedBeforeAFailureOfTheSource() async throws {
    let db = try database()
    // The source fails right after the refused snapshot, so the run is at the source when the
    // write fails. The write is of the earlier snapshot, so its error is the one that is thrown.
    await #expect {
      try await db.archiveSnapshots(
        Snapshots(items: [snapshot(Self.second), snapshot(Self.first)], ending: .fail), total: 3)
    } throws: { error in
      guard case ArchiveRunError.cannotApply(let tag, _) = error else { return false }
      return tag == Self.first
    }
    #expect(try await db.archiveLastTag() == Self.second)
  }

  @Test func aFailureOfTheSourceStillWritesTheSnapshotsBeforeIt() async throws {
    let db = try database()
    let events = ProgressEvents()
    await #expect(throws: SourceFailure.self) {
      try await db.archiveSnapshots(
        Snapshots(items: [snapshot(Self.first), snapshot(Self.second)], ending: .fail), total: 3,
        progress: events.report)
    }
    #expect(try await db.archiveLastTag() == Self.second)
    #expect(
      await events.all() == [
        ArchiveProgress(applied: 1, total: 3), ArchiveProgress(applied: 2, total: 3),
      ])
  }

  @Test(.timeLimit(.minutes(1)))
  func aCancelledRunWritesTheSnapshotsItHasAndStops() async throws {
    let db = try database()
    let events = ProgressEvents()
    let run = Task {
      try await db.archiveSnapshots(
        Snapshots(items: [snapshot(Self.first), snapshot(Self.second)], ending: .hang), total: 3,
        progress: events.report)
    }
    // Both are written, and the run waits for the third.
    await events.wait(for: 2)
    run.cancel()
    await #expect(throws: CancellationError.self) { try await run.value }
    #expect(try await db.archiveLastTag() == Self.second)
  }
}

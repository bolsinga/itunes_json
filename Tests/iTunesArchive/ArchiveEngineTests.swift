//
//  ArchiveEngineTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// `Tag` alone is the one of Testing.
private typealias Snapshot = iTunesArchive.Tag<[Track]>

private struct SourceFailure: Error {}

private actor Gate {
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

private actor Recorder {
  private(set) var values = [ArchiveProgress]()

  func add(_ value: ArchiveProgress) { values.append(value) }
}

/// The snapshots, and then what the sequence does.
private struct Snapshots: AsyncSequence, Sendable {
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

private struct Source: ArchiveSnapshotSource {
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

struct ArchiveEngineTests {
  private static let mar1 = "2026-03-01T10:21:22Z"
  private static let mar9 = "2026-03-09T10:31:32Z"

  private let first = ("iTunes-V40-2026-01-01", [track(id: 1, playCount: 40, playDate: mar1)])
  private let second = ("iTunes-V40-2026-01-02", [track(id: 1, playCount: 43, playDate: mar9)])
  private let third = ("iTunes-V40-2026-01-03", [track(id: 1, playCount: 44, playDate: mar9)])

  private static func track(id: UInt, playCount: Int? = nil, playDate: String? = nil) -> Track {
    Track(
      album: "Album", artist: "Artist", dateAdded: "2020-01-01T00:00:00Z", name: "Song",
      persistentID: id, playCount: playCount, playDateUTC: playDate, totalTime: 1000,
      trackCount: 2, trackNumber: 1, year: 2000)
  }

  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "ArchiveEngineTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func names(in directory: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
  }

  private func lastTag(of file: URL) async throws -> String? {
    let db = try Database(
      context: Database.Context(storage: .file(file), loggingToken: nil, readOnly: true))
    let tag = try await db.archiveLastTag()
    await db.close()
    return tag
  }

  /// Waits until `condition` is true.
  private func wait(for condition: () async -> Bool) async throws {
    for _ in 0..<500 {
      if await condition() { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Timed out waiting.")
  }

  // MARK: Create

  @Test func createBuildsTheArchiveAndReportsProgress() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let recorder = Recorder()

    let summary = try await ArchiveEngine(file: file).create(
      from: Source(all: [first, second])
    ) { progress in
      Task { await recorder.add(progress) }
    }

    #expect(summary.applied == 2)
    #expect(summary.lastTag == second.0)
    #expect(try await lastTag(of: file) == second.0)
    // The temporary file was moved, and only the lock file is left beside the archive.
    #expect(try names(in: directory) == ["itunes.db", "itunes.db.lock"])
    try await wait { await recorder.values.count == 2 }
    #expect(
      await recorder.values.sorted { $0.applied < $1.applied } == [
        ArchiveProgress(applied: 1, total: 2), ArchiveProgress(applied: 2, total: 2),
      ])
  }

  @Test func createReplacesTheArchiveAndDropsTheTagsItDoesNotHave() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    _ = try await engine.create(from: Source(all: [first, second, third]))
    #expect(try await lastTag(of: file) == third.0)

    _ = try await engine.create(from: Source(all: [first]))
    #expect(try await lastTag(of: file) == first.0)
  }

  @Test func aFailedCreateLeavesThePreviousArchiveAndNoTemporaryFile() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    _ = try await engine.create(from: Source(all: [first]))
    let before = try Data(contentsOf: file)

    await #expect(throws: SourceFailure.self) {
      _ = try await engine.create(from: Source(all: [first, second], ending: .fail))
    }

    #expect(try Data(contentsOf: file) == before)
    #expect(try names(in: directory) == ["itunes.db", "itunes.db.lock"])
  }

  @Test func aCancelledCreateLeavesThePreviousArchiveAndThrowsCancellationError() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    _ = try await engine.create(from: Source(all: [first]))
    let before = try Data(contentsOf: file)
    let recorder = Recorder()

    let task = Task {
      try await engine.create(from: Source(all: [first, second, third], ending: .hang)) {
        progress in Task { await recorder.add(progress) }
      }
    }
    try await wait { await recorder.values.count == 3 }
    task.cancel()

    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(try Data(contentsOf: file) == before)
    #expect(try names(in: directory) == ["itunes.db", "itunes.db.lock"])
  }

  @Test func aStaleTemporaryFileIsReplaced() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    try Data("not a database".utf8).write(to: directory.appending(path: "itunes.db.tmp"))

    _ = try await ArchiveEngine(file: file).create(from: Source(all: [first]))

    #expect(try await lastTag(of: file) == first.0)
    #expect(try names(in: directory) == ["itunes.db", "itunes.db.lock"])
  }

  // MARK: Update

  @Test func updateMakesTheArchiveAndThenAppliesOnlyTheNewSnapshots() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)

    let one = try await engine.update(from: Source(all: [first]))
    #expect(one.applied == 1)
    let two = try await engine.update(from: Source(all: [first, second, third]))
    #expect(two.applied == 2)
    #expect(two.lastTag == third.0)
    let none = try await engine.update(from: Source(all: [first, second, third]))
    #expect(none.applied == 0)
    #expect(none.lastTag == third.0)
  }

  @Test func aCancelledUpdateKeepsTheSnapshotsBeforeAndTheNextUpdateContinues() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    let recorder = Recorder()

    let task = Task {
      try await engine.update(from: Source(all: [first, second], ending: .hang)) { progress in
        Task { await recorder.add(progress) }
      }
    }
    try await wait { await recorder.values.count == 2 }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
    #expect(try await lastTag(of: file) == second.0)

    let summary = try await engine.update(from: Source(all: [first, second, third]))
    #expect(summary.applied == 1)
    #expect(summary.lastTag == third.0)
  }

  // MARK: Lock

  @Test func aSecondRunOnTheSameFileIsRefusedWhileTheFirstRuns() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    let gate = Gate()

    let running = Task { try await engine.update(from: Source(all: [first], gate: gate)) }
    try await wait { await gate.hasWaiters }

    await #expect(throws: ArchiveRunError.self) {
      _ = try await engine.update(from: Source(all: [second]))
    }
    await #expect(throws: ArchiveRunError.self) {
      _ = try await engine.create(from: Source(all: [second]))
    }

    await gate.open()
    let summary = try await running.value
    #expect(summary.lastTag == first.0)

    // The lock is gone with the first run, and the file it left does not lock anything.
    let again = try await engine.update(from: Source(all: [first, second]))
    #expect(again.applied == 1)
  }

  // MARK: Verify

  @Test func verifyAcceptsAnArchiveThatEqualsItsRebuild() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    let source = Source(all: [first, second, third])
    _ = try await engine.update(from: Source(all: [first]))
    _ = try await engine.update(from: source)

    let summary = try await engine.verify(against: source)
    #expect(summary.applied == 3)
    #expect(summary.lastTag == third.0)
  }

  @Test func verifyOnlyRebuildsUpToTheNewestSnapshotTheArchiveHas() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    _ = try await engine.update(from: Source(all: [first, second]))

    let summary = try await engine.verify(against: Source(all: [first, second, third]))
    #expect(summary.applied == 2)
    #expect(summary.lastTag == second.0)
  }

  @Test func verifyFailsForAnArchiveThatIsNotThere() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    await #expect(throws: ArchiveRunError.self) {
      _ = try await ArchiveEngine(file: directory.appending(path: "itunes.db")).verify(
        against: Source(all: [first]))
    }
  }

  @Test func verifyReportsADifference() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "itunes.db")
    let engine = ArchiveEngine(file: file)
    _ = try await engine.update(from: Source(all: [first]))

    // The rebuild is of other snapshots with the same tag.
    let other = (first.0, [Self.track(id: 2)])
    await #expect(throws: ArchiveVerifyError.self) {
      _ = try await engine.verify(against: Source(all: [other]))
    }
  }

  // MARK: Progress stream

  @Test func theStreamReportsProgressAndFinishes() async throws {
    let stream = ArchiveProgress.stream { progress in
      progress(ArchiveProgress(applied: 1, total: 2))
      progress(ArchiveProgress(applied: 2, total: 2))
      return ArchiveRunSummary(applied: 2, lastTag: nil, findings: [:])
    }

    var seen = [ArchiveProgress]()
    for try await progress in stream { seen.append(progress) }
    #expect(seen == [ArchiveProgress(applied: 1, total: 2), ArchiveProgress(applied: 2, total: 2)])
  }

  @Test func theStreamThrowsTheErrorOfTheRun() async throws {
    let stream = ArchiveProgress.stream { _ in throw SourceFailure() }
    await #expect(throws: SourceFailure.self) {
      for try await _ in stream {}
    }
  }

  @Test func endingTheStreamCancelsTheRun() async throws {
    let recorder = Recorder()
    func readOne() async throws {
      let stream = ArchiveProgress.stream { progress in
        progress(ArchiveProgress(applied: 1, total: 9))
        try await withTaskCancellationHandler {
          try await Task.sleep(for: .seconds(60))
        } onCancel: {
          Task { await recorder.add(ArchiveProgress(applied: -1, total: -1)) }
        }
        return ArchiveRunSummary(applied: 1, lastTag: nil, findings: [:])
      }
      for try await _ in stream { break }
    }

    try await readOne()
    try await wait { await !recorder.values.isEmpty }
    #expect(await recorder.values == [ArchiveProgress(applied: -1, total: -1)])
  }

  // MARK: Integrity

  @Test func anIntactDatabasePassesTheIntegrityCheck() async throws {
    let db = try Database(context: Database.Context(storage: .memory, loggingToken: nil))
    try await db.checkIntegrity()
    await db.close()
  }
}

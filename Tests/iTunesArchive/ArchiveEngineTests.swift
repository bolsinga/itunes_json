//
//  ArchiveEngineTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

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
    try await waitUntil { await recorder.values.count == 2 }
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
    try await waitUntil { await recorder.values.count == 3 }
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
    try await waitUntil { await recorder.values.count == 2 }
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
    try await waitUntil { await gate.hasWaiters }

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
}

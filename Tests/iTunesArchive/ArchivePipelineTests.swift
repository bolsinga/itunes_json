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

  // MARK: Album findings at the same time

  private func fullTrack(
    _ id: UInt, album: String, artist: String, name: String = "Song", albumArtist: String? = nil,
    trackNumber: Int = 1, trackCount: Int = 3, discNumber: Int = 1, discCount: Int = 1,
    dateAdded: String = "2020-01-01T00:00:00Z"
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, dateAdded: dateAdded,
      discCount: discCount, discNumber: discNumber, name: "\(name) \(id)", persistentID: id,
      totalTime: 1000, trackCount: trackCount, trackNumber: trackNumber, year: 2000)
  }

  /// Every album finding and a date added that changes, so the order the findings are written in
  /// is checked: the catalog's, the albums', the date added's and then the plays'.
  private func everyFinding(dateAdded: String) -> [Track] {
    [
      // albumSplit: one album, two track counts.
      fullTrack(1, album: "Split", artist: "A", trackCount: 2),
      fullTrack(2, album: "Split", artist: "A", trackNumber: 2, trackCount: 3),
      // duplicateTrackNumber.
      fullTrack(3, album: "Dup", artist: "B"),
      fullTrack(4, album: "Dup", artist: "B"),
      // compilationFlagMismatch: Various Artists with no flag.
      fullTrack(5, album: "Comp", artist: "C", albumArtist: "Various Artists"),
      fullTrack(6, album: "Comp", artist: "D", albumArtist: "Various Artists", trackNumber: 2),
      // discNameMismatch.
      fullTrack(7, album: "Disc [Disc 1]", artist: "E", discNumber: 1, discCount: 2),
      fullTrack(8, album: "Disc [Disc 2]", artist: "E", discNumber: 2, discCount: 2),
      // albumTitleVariant.
      fullTrack(9, album: "Fade", artist: "F"),
      fullTrack(10, album: "Fade (Bonus)", artist: "F"),
      // dateAddedChanged, when the date is not the one before.
      fullTrack(11, album: "Plain", artist: "G", dateAdded: dateAdded),
    ]
  }

  private var everyFindingSnapshots: [Snapshot] {
    [
      // Nothing is wrong yet, and then everything is at once, with a date added that changed.
      Snapshot(
        tag: Self.first,
        item: [fullTrack(11, album: "Plain", artist: "G", dateAdded: "2020-01-01T00:00:00Z")]),
      Snapshot(tag: Self.second, item: everyFinding(dateAdded: "2020-06-15T12:34:56Z")),
      Snapshot(tag: Self.third, item: everyFinding(dateAdded: "2020-06-15T12:34:56Z")),
    ]
  }

  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "ArchivePipelineTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  @Test func theAlbumFindingsAreInTheOrderTheyAreWritten() {
    let tracks = everyFinding(dateAdded: "2020-01-01T00:00:00Z")
    #expect(
      tracks.albumFindings
        == tracks.albumSplitFindings + tracks.duplicateTrackNumberFindings
        + tracks.compilationFlagFindings + tracks.discNameFindings
        + tracks.albumTitleVariantFindings)
    #expect(Set(tracks.albumFindings.map(\.code)).count == 5)
  }

  @Test func theStepsOfApplyAreApply() {
    var steps = ArchiveState()
    var whole = ArchiveState()
    for snapshot in everyFindingSnapshots {
      let prepared = steps.prepare(snapshot)
      let folded = steps.fold(prepared)
      let byStep = steps.finish(
        prepared, folded, albumFindings: prepared.reduction.tracks.albumFindings)
      let byApply = whole.apply(snapshot)
      #expect(byStep.findings == byApply.findings)
      #expect(byStep.catalog == byApply.catalog)
      #expect(byStep.dateAddedChanges == byApply.dateAddedChanges)
    }
    #expect(steps == whole)
  }

  @Test func aSnapshotStagedAtTheSameTimeAsItsFindingsIsTheOneStagedOneByOne() async {
    for snapshot in everyFindingSnapshots {
      let oneByOne = StagedSnapshot(snapshot)
      let atOnce = await StagedSnapshot.stage(snapshot)
      #expect(atOnce.tag == oneByOne.tag)
      #expect(atOnce.reduction.tracks == oneByOne.reduction.tracks)
      #expect(atOnce.reduction.findings == oneByOne.reduction.findings)
      #expect(atOnce.albumFindings == oneByOne.albumFindings)
      #expect(atOnce.catalog == oneByOne.catalog)
      #expect(atOnce.incomplete == oneByOne.incomplete)
    }
    #expect(!(await StagedSnapshot.stage(everyFindingSnapshots[1])).albumFindings.isEmpty)
  }

  private func numbered(_ count: Int) -> [Snapshot] {
    (1...count).map { Snapshot(tag: "iTunes-V1-2020-01-\(String(format: "%02d", $0))", item: []) }
  }

  @Test func theLeftoversOfMoreSnapshotsThanTheLimitAreAllFreed() async {
    var state = ArchiveState()
    var releaser = SnapshotReleaser(limit: 2)
    for snapshot in everyFindingSnapshots + everyFindingSnapshots {
      let staged = await StagedSnapshot.stage(snapshot)
      let prepared = state.prepare(staged)
      await releaser.release(
        SnapshotReleaser.Leftovers(staged: consume staged, prepared: consume prepared))
    }
    await releaser.finish()
    // Another call has nothing left to wait for.
    await releaser.finish()
  }

  @Test func theSnapshotsAreStagedInTheOrderTheyAreGiven() async throws {
    let snapshots = numbered(20)
    var staged = StagedSnapshots(Snapshots(items: snapshots, ending: .finish), ahead: 3)
    defer { staged.cancel() }
    var tags = [String]()
    while let next = try await staged.next() { tags.append(next.tag) }
    #expect(tags == snapshots.map(\.tag))
  }

  @Test func noSnapshotsAreNoStagedSnapshots() async throws {
    var staged = StagedSnapshots(Snapshots(items: [], ending: .finish), ahead: 3)
    defer { staged.cancel() }
    #expect(try await staged.next() == nil)
  }

  @Test func aFailureEndsTheStagedSnapshotsAfterTheOnesBeforeIt() async throws {
    var staged = StagedSnapshots(Snapshots(items: numbered(5), ending: .fail), ahead: 2)
    defer { staged.cancel() }
    var count = 0
    await #expect(throws: SourceFailure.self) {
      while try await staged.next() != nil { count += 1 }
    }
    #expect(count == 5)
  }

  @Test func cancellingWhileWaitingForASnapshotThrowsAndDoesNotEndTheSnapshots() async {
    let reached = Gate()
    let task = Task {
      var staged = StagedSnapshots(Snapshots(items: numbered(2), ending: .hang), ahead: 2)
      defer { staged.cancel() }
      var count = 0
      while try await staged.next() != nil {
        count += 1
        if count == 2 { await reached.open() }
      }
    }
    await reached.wait()
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  @Test func theFindingsAreWrittenInTheSameOrderWhenTheyAreWorkedOutAtOnce() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    // One by one, with `apply`.
    let serial = try Database(
      context: Database.Context(
        storage: .file(directory.appending(path: "serial.db")), loggingToken: nil))
    try await serial.prepareArchive()
    var state = ArchiveState()
    for snapshot in everyFindingSnapshots {
      try await serial.writeArchive(state.apply(snapshot))
    }

    // As the archive step does them.
    let pipelined = try Database(
      context: Database.Context(
        storage: .file(directory.appending(path: "pipelined.db")), loggingToken: nil))
    _ = try await pipelined.archiveSnapshots(
      Snapshots(items: everyFindingSnapshots, ending: .finish), total: 3)

    // Every column of every table, the ids of the findings included.
    let differences = try await serial.archiveDifferences(
      rebuiltAt: directory.appending(path: "pipelined.db").path)
    #expect(differences.isEmpty, "\(differences)")

    // So that it is not equal for having nothing in it.
    let codes = try await pipelined.execute(
      query: "SELECT DISTINCT code FROM findings ORDER BY code", arguments: []
    ).first?.compactMap { $0.first?.value.string }
    #expect(
      codes == [
        "albumSplit", "albumTitleVariant", "compilationFlagMismatch", "dateAddedChanged",
        "discNameMismatch", "duplicateTrackNumber",
      ])

    // Written in the order of the findings: the albums', and then the date added's.
    let written = try await pipelined.execute(
      query: "SELECT code FROM findings WHERE tag = '\(Self.second)' ORDER BY id", arguments: []
    ).first?.compactMap { $0.first?.value.string }
    #expect(
      written == [
        "albumSplit", "duplicateTrackNumber", "compilationFlagMismatch", "discNameMismatch",
        "albumTitleVariant", "dateAddedChanged",
      ])
    await serial.close()
    await pipelined.close()
  }

  @Test func theSameFindingsComeEveryTime() async throws {
    var results = Set<[String]>()
    for _ in 0..<25 {
      let db = try database()
      _ = try await db.archiveSnapshots(
        Snapshots(items: everyFindingSnapshots, ending: .finish), total: 3)
      let rows = try await db.execute(
        query: "SELECT id, tag, code, detail FROM findings ORDER BY id", arguments: []
      ).first?.map { $0.map(\.value.description).joined(separator: "|") }
      results.insert(rows ?? [])
      await db.close()
    }
    #expect(results.count == 1)
    // Each of the six is written once, since the later snapshots repeat them.
    #expect(results.first?.count == 6)
  }
}

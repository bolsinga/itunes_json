//
//  ArchiveWindowModelTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Synchronization
import Testing

@testable import iTunesArchive
@testable import iTunesUI

private let counts = ArchiveCounts(artists: 1, songs: 2, albums: 3, plays: 4)

/// Answers `counts()` from a list of outcomes, the last one repeating.
private final class FakeReader: ArchiveReading, @unchecked Sendable {
  private let outcomes: [Result<ArchiveCounts, any Error>]
  private var asked = 0
  private(set) var closed = 0

  init(_ outcomes: Result<ArchiveCounts, any Error>...) { self.outcomes = outcomes }

  func counts() async throws -> ArchiveCounts {
    let outcome = outcomes[min(asked, outcomes.count - 1)]
    asked += 1
    return try outcome.get()
  }
  func top(_ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, limit: Int)
    async throws -> [RankedItem]
  { [] }
  func playYears() async throws -> [Int] { [] }
  func playsPerYear() async throws -> [YearPlays] { [] }
  func close() async { closed += 1 }
}

/// Finishes right after its progress, or runs until it is cancelled.
private struct FakeMaintainer: ArchiveMaintaining {
  enum Behavior {
    case finish([ArchiveProgress])
    case fail(any Error)
    case untilCancelled
  }
  let behavior: Behavior
  /// Called when a run starts.
  var onRun: @Sendable () -> Void = {}

  private func run() -> AsyncThrowingStream<ArchiveProgress, any Error> {
    onRun()
    let (stream, continuation) = AsyncThrowingStream<ArchiveProgress, any Error>.makeStream()
    switch behavior {
    case .finish(let progress):
      for item in progress { continuation.yield(item) }
      continuation.finish()
    case .fail(let error):
      continuation.finish(throwing: error)
    case .untilCancelled:
      break
    }
    return stream
  }

  func create() -> AsyncThrowingStream<ArchiveProgress, any Error> { run() }
  func update() -> AsyncThrowingStream<ArchiveProgress, any Error> { run() }
}

@MainActor
struct ArchiveWindowModelTests {
  private let file = URL(filePath: "/tmp/none.db")

  private func model(
    reader: FakeReader, maintainer: FakeMaintainer? = nil
  ) -> ArchiveWindowModel {
    ArchiveWindowModel(file: file, maintainer: maintainer, open: { _ in reader })
  }

  @Test func coldLaunchWithADatabaseIsReady() async {
    let model = model(reader: FakeReader(.success(counts)))
    await model.load()
    #expect(model.state == .ready(counts))
  }

  @Test func noFileIsNoDatabase() async {
    let model = ArchiveWindowModel(
      file: file, open: { throw ArchiveRunError.noArchive(path: $0.path) })
    await model.load()
    #expect(model.state == .noDatabase)
  }

  @Test func anotherSchemaNeedsARecreate() async {
    let model = model(
      reader: FakeReader(.failure(ArchiveReadError.schemaVersion(found: "5", expected: "6"))))
    await model.load()
    #expect(model.state == .needsRecreate)
  }

  @Test func aHotJournalIsAnInterruptedUpdateAndNotARecreate() async {
    let model = model(
      reader: FakeReader(.failure(ArchiveReadError.interruptedUpdate(path: "/tmp/none.db"))))
    await model.load()
    #expect(model.state == .interruptedUpdate)
  }

  @Test func anotherFailureShowsItsMessage() async {
    let model = model(reader: FakeReader(.failure(ArchiveRunError.noSnapshots)))
    await model.load()
    #expect(model.state == .failed(message: "The archive has no snapshots."))
  }

  @Test func aReadyModelMovesToInterruptedWhenALaterQueryFails() async {
    let model = model(
      reader: FakeReader(
        .success(counts), .failure(ArchiveReadError.interruptedUpdate(path: "/tmp/none.db"))))
    await model.load()
    #expect(model.state == .ready(counts))
    await model.load()
    #expect(model.state == .interruptedUpdate)
  }

  @Test func aModelWithNoMaintainerHasNoActions() async {
    let model = model(reader: FakeReader(.success(counts)))
    await model.load()
    #expect(model.actions.create == nil)
    #expect(model.actions.update == nil)
  }

  @Test func actionsFollowTheState() async {
    let model = ArchiveWindowModel(
      file: file, maintainer: FakeMaintainer(behavior: .finish([])),
      open: { throw ArchiveRunError.noArchive(path: $0.path) })
    await model.load()
    #expect(model.actions.create != nil)
    #expect(model.actions.update == nil)
  }

  @Test func createLetsGoOfTheFileBeforeItReplacesIt() async {
    let reader = FakeReader(.success(counts))
    let closedWhenItStarted = Mutex(-1)
    var maintainer = FakeMaintainer(behavior: .finish([]))
    maintainer.onRun = { closedWhenItStarted.withLock { $0 = reader.closed } }
    let model = model(reader: reader, maintainer: maintainer)
    await model.load()
    model.create()
    await model.finished()
    #expect(closedWhenItStarted.withLock { $0 } == 1)
    #expect(model.state == .ready(counts))
  }

  @Test func updateKeepsTheFileOpen() async {
    let reader = FakeReader(.success(counts))
    let model = model(reader: reader, maintainer: FakeMaintainer(behavior: .finish([])))
    await model.load()
    model.update()
    await model.finished()
    #expect(reader.closed == 0)
  }

  @Test func updateRunsThenShowsTheCounts() async {
    let model = model(
      reader: FakeReader(.success(counts)),
      maintainer: FakeMaintainer(behavior: .finish([ArchiveProgress(applied: 1, total: 1)])))
    model.update()
    #expect(model.isWorking)
    await model.finished()
    #expect(model.state == .ready(counts))
  }

  @Test func aFailedRunShowsTheError() async {
    let model = model(
      reader: FakeReader(.success(counts)),
      maintainer: FakeMaintainer(behavior: .fail(ArchiveRunError.locked(path: "/tmp/none.db"))))
    model.create()
    await model.finished()
    #expect(model.state == .failed(message: "Another create or update of /tmp/none.db is running."))
  }

  @Test func cancelStopsTheRunAndShowsTheArchive() async {
    let model = model(
      reader: FakeReader(.success(counts)), maintainer: FakeMaintainer(behavior: .untilCancelled))
    await model.load()
    model.create()
    #expect(model.state == .working(ArchiveProgress(applied: 0, total: 0), last: counts))
    model.cancel()
    #expect(model.state == .cancelling)
    await model.finished()
    #expect(model.state == .ready(counts))
  }

  @Test func onlyOneRunAtATime() async {
    let model = model(
      reader: FakeReader(.success(counts)), maintainer: FakeMaintainer(behavior: .untilCancelled))
    model.create()
    #expect(model.actions.create == nil)
    #expect(model.actions.update == nil)
    #expect(model.actions.cancel != nil)
    model.update()
    model.cancel()
    await model.finished()
  }
}

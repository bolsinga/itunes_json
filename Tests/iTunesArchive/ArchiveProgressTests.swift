//
//  ArchiveProgressTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct ArchiveProgressTests {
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

  @Test(.timeLimit(.minutes(1))) func endingTheStreamCancelsTheRun() async throws {
    let (cancelled, cancelledContinuation) = AsyncStream<Void>.makeStream()
    func readOne() async throws {
      let stream = ArchiveProgress.stream { progress in
        progress(ArchiveProgress(applied: 1, total: 9))
        try await withTaskCancellationHandler {
          try await suspendUntilCancelled()
        } onCancel: {
          cancelledContinuation.yield()
        }
        return ArchiveRunSummary(applied: 1, lastTag: nil, findings: [:])
      }
      for try await _ in stream { break }
    }

    try await readOne()
    // Returns when the run was cancelled.
    for await _ in cancelled { return }
    Issue.record("The run was not cancelled.")
  }
}

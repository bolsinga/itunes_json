//
//  ArchiveProgress.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// How far a create or an update is.
public struct ArchiveProgress: Sendable, Equatable {
  /// The snapshots applied so far.
  public var applied: Int
  /// The snapshots this run applies.
  public var total: Int

  public init(applied: Int, total: Int) {
    self.applied = applied
    self.total = total
  }
}

extension ArchiveProgress {
  /// A stream of the progress of `work`, which starts now. Ending the stream cancels `work`.
  package static func stream(
    running work:
      @escaping @Sendable (@escaping @Sendable (ArchiveProgress) -> Void) async throws ->
      ArchiveRunSummary
  ) -> AsyncThrowingStream<ArchiveProgress, any Error> {
    let (stream, continuation) = AsyncThrowingStream<ArchiveProgress, any Error>.makeStream()
    let task = Task.detached {
      do {
        _ = try await work { continuation.yield($0) }
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    continuation.onTermination = { _ in task.cancel() }
    return stream
  }
}

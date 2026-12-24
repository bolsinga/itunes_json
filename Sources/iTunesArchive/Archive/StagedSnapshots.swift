//
//  StagedSnapshots.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// The snapshots of a sequence, staged a few ahead of the one that is being applied, and in the
/// same order. At most `ahead` are staged or waiting beyond the one the caller has, so the memory
/// does not grow with the number of snapshots. They share `names`. A failure ends the sequence after the snapshots
/// before it.
struct StagedSnapshots {
  private var staged: AsyncThrowingStream<Task<StagedSnapshot, Never>, any Error>.Iterator
  private let room: AsyncStream<Void>.Continuation
  private let pump: Task<Void, Never>

  init(
    _ snapshots: some AsyncSequence<Tag<[Track]>, any Error> & Sendable, ahead: Int,
    names: AlbumNameCache = AlbumNameCache()
  ) {
    let (staged, stagedContinuation) = AsyncThrowingStream.makeStream(
      of: Task<StagedSnapshot, Never>.self, throwing: (any Error).self)
    let (roomStream, room) = AsyncStream.makeStream(of: Void.self)
    for _ in 0..<Swift.max(ahead, 1) { room.yield() }
    self.staged = staged.makeAsyncIterator()
    self.room = room
    // The snapshots are pulled here one at a time, and each is staged on its own.
    self.pump = Task.detached {
      do {
        var iterator = snapshots.makeAsyncIterator()
        for await _ in roomStream {
          guard let snapshot = try await iterator.next() else { break }
          stagedContinuation.yield(
            Task.detached { await StagedSnapshot.stage(snapshot, names: names) })
        }
        stagedContinuation.finish()
      } catch {
        stagedContinuation.finish(throwing: error)
      }
    }
  }

  mutating func next() async throws -> StagedSnapshot? {
    guard let task = try await staged.next() else {
      // A stream that is cancelled ends, which is not the end of the snapshots.
      try Task.checkCancellation()
      return nil
    }
    let snapshot = await task.value
    room.yield()
    return snapshot
  }

  /// Stops pulling snapshots, which cancels the ones that are being read.
  func cancel() {
    pump.cancel()
    room.finish()
  }
}

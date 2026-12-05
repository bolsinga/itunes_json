//
//  ArchiveDriver.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation
import iTunesArchive

/// Reads one value for each tag, a few at a time, and gives them in the order of the tags.
///
/// It reads when the consumer asks, so at most `window` tags are being read or are waiting, and a
/// slow consumer holds the reading back. The memory does not grow with the number of tags. A
/// failure ends the sequence after the values before it.
struct OrderedReads<T: Sendable>: AsyncSequence {
  typealias Element = Tag<T>

  let tags: [String]
  let window: Int
  let produce: @Sendable (String) async throws -> T

  func makeAsyncIterator() -> Iterator {
    Iterator(tags: tags, window: Swift.max(window, 1), produce: produce)
  }

  struct Iterator: AsyncIteratorProtocol {
    let tags: [String]
    let window: Int
    let produce: @Sendable (String) async throws -> T
    private var next = 0
    private var pending = [Task<Tag<T>, any Error>]()

    init(tags: [String], window: Int, produce: @escaping @Sendable (String) async throws -> T) {
      self.tags = tags
      self.window = window
      self.produce = produce
    }

    mutating func next() async throws -> Tag<T>? {
      try Task.checkCancellation()
      while next < tags.count && pending.count < window {
        let tag = tags[next]
        let produce = self.produce
        pending.append(
          Task.detached {
            do {
              return Tag(tag: tag, item: try await produce(tag))
            } catch {
              // A read that was cancelled can fail in any way, and is not a failure to read.
              if Task.isCancelled { throw CancellationError() }
              throw ArchiveRunError.cannotRead(tag: tag, error: error)
            }
          })
        next += 1
      }
      guard !pending.isEmpty else { return nil }
      // The reads are not children of this task, so cancelling it has to cancel them.
      let reading = pending
      let first = pending.removeFirst()
      do {
        return try await withTaskCancellationHandler {
          try await first.value
        } onCancel: {
          for task in reading { task.cancel() }
        }
      } catch {
        for task in pending { task.cancel() }
        pending = []
        next = tags.count
        throw error
      }
    }
  }
}

extension Repository: ArchiveSnapshotSource {
  /// The snapshots after `tag`, if there is one, up to `last`, if there is one, in tag order. The
  /// tags are the ones `tagDatum()` reads. A few are read and decoded at once, and one is applied
  /// at a time. Ten keeps the thread that applies them from waiting for a read. More does not
  /// make a run shorter, and holds more snapshots at once.
  func reads(after tag: String?, through last: String? = nil, window: Int = 10) async throws
    -> OrderedReads<[Track]>
  {
    try await git.status()
    let tags = try await git.tags().stampOrderedMatching(after: tag, through: last)
    let git = self.git
    let filename = backupFile.filename
    return OrderedReads(tags: tags, window: window) { tag in
      try Track.snapshot(from: try await git.show(commit: tag, path: filename))
    }
  }

  func snapshots(after tag: String?, through last: String?) async throws
    -> ArchivePlan<OrderedReads<[Track]>>
  {
    let reads = try await reads(after: tag, through: last)
    return ArchivePlan(total: reads.tags.count, snapshots: reads)
  }
}

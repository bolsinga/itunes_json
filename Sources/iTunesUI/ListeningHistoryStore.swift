//
//  ListeningHistoryStore.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// The listening history of an archive, read once for the reports that share it. It keeps the
/// history of one policy and one archive, so a change of either reads it again and the history of
/// the one before is let go.
@MainActor
public final class ListeningHistoryStore {
  /// What the history is of.
  struct Source: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  private struct Entry {
    let source: Source
    /// Tells this entry from another one that has the same source.
    let generation: Int
    /// The read, which is the history once it is done. Callers wait on it and none of them owns it.
    let read: Task<ListeningHistory, any Error>
  }

  private let reader: any ArchiveReading
  private var entry: Entry?
  private var generations = 0

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// The history, which is read if it is not the one that was asked for last. Callers that ask for
  /// the same one while it is read wait for the same read. A caller that is cancelled does not
  /// stop the read for the others, and throws `CancellationError` when the read is done. A read
  /// that fails is not kept, so the next call reads again.
  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history again.
  func history(policy: ListeningPolicy, counts: ArchiveCounts?) async throws -> ListeningHistory {
    let entry = entry(for: Source(policy: policy, counts: counts))
    let history: ListeningHistory
    do {
      history = try await entry.read.value
    } catch {
      if self.entry?.generation == entry.generation { self.entry = nil }
      throw error
    }
    try Task.checkCancellation()
    return history
  }

  private func entry(for source: Source) -> Entry {
    if let entry, entry.source == source { return entry }
    generations += 1
    let policy = source.policy
    let made = Entry(
      source: source, generation: generations,
      read: Task { [reader] in try await reader.listeningHistory(policy: policy) })
    entry = made
    return made
  }
}

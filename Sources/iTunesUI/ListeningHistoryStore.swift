//
//  ListeningHistoryStore.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import iTunesArchive

/// The listening history of an archive, read once for the reports that share it. It keeps the
/// histories of the last two policies and archives that were asked for, so that a report that
/// uses all of the history and the others that use the history from a year can be shown one after
/// another without a read each time. A third one lets go of the one asked for longest ago. The
/// history of the songs added (RFC 0008, Step 7) has a place of its own, so that it does not push
/// out a history of plays, or they it.
@MainActor
final class ListeningHistoryStore {
  /// What the history is of.
  struct Source: Hashable {
    let measure: ListeningMeasure
    let policy: ListeningPolicy
    let counts: ArchiveCounts?

    /// The songs added are all of the history whatever the start is, so their policy is only the
    /// time zone of the one asked for.
    init(measure: ListeningMeasure = .plays, policy: ListeningPolicy, counts: ArchiveCounts?) {
      self.measure = measure
      self.policy = measure == .additions ? .all(timeZone: policy.timeZone) : policy
      self.counts = counts
    }
  }

  private struct Entry {
    let source: Source
    /// Tells this entry from another one that has the same source.
    let generation: Int
    /// The read, which is the history once it is done. Callers wait on it and none of them owns it.
    let read: Task<ListeningHistory, any Error>
  }

  private let reader: any ArchiveReading
  /// The newest first.
  private var entries = [Entry]()
  private var generations = 0
  /// How many histories of a measure are kept.
  static func capacity(of measure: ListeningMeasure) -> Int {
    switch measure {
    case .plays: 2
    case .additions: 1
    }
  }

  init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// The history, which is read if it is not the one that was asked for last. Callers that ask for
  /// the same one while it is read wait for the same read. A caller that is cancelled does not
  /// stop the read for the others, and throws `CancellationError` when the read is done. A read
  /// that fails is not kept, so the next call reads again.
  /// - Parameter measure: The plays, or the songs added, whose history has all of the time whatever
  ///   the start of the policy is.
  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history again.
  /// - Parameter inLibrary: Whether to leave out the songs that are no longer in the library. The
  ///   history that is kept has them, and they are left out of the one returned.
  func history(
    _ measure: ListeningMeasure = .plays, policy: ListeningPolicy, counts: ArchiveCounts?,
    inLibrary: Bool = false
  ) async throws -> ListeningHistory {
    let entry = entry(for: Source(measure: measure, policy: policy, counts: counts))
    let history: ListeningHistory
    do {
      history = try await entry.read.value
    } catch {
      entries.removeAll { $0.generation == entry.generation }
      throw error
    }
    try Task.checkCancellation()
    guard inLibrary else { return history }
    let kept = await Self.inLibrary(history)
    try Task.checkCancellation()
    return kept
  }

  /// Leaves out the songs that are no longer in the library, off the main actor.
  @concurrent
  private static func inLibrary(_ history: ListeningHistory) async -> ListeningHistory {
    history.inLibrary()
  }

  private func entry(for source: Source) -> Entry {
    if let index = entries.firstIndex(where: { $0.source == source }) {
      // The one that is asked for is the newest.
      let found = entries.remove(at: index)
      entries.insert(found, at: 0)
      return found
    }
    generations += 1
    let policy = source.policy
    let read: Task<ListeningHistory, any Error> =
      switch source.measure {
      case .plays: Task { [reader] in try await reader.listeningHistory(policy: policy) }
      case .additions:
        Task { [reader] in try await reader.additionsHistory(timeZone: policy.timeZone) }
      }
    let made = Entry(source: source, generation: generations, read: read)
    entries.insert(made, at: 0)
    // The oldest of the measure goes when it has more than it keeps.
    let measure = source.measure
    if entries.count(where: { $0.source.measure == measure }) > Self.capacity(of: measure),
      let oldest = entries.lastIndex(where: { $0.source.measure == measure })
    {
      entries.remove(at: oldest)
    }
    return made
  }
}

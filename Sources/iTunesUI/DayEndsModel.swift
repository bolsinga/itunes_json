//
//  DayEndsModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Observation
import iTunesArchive

/// The artists or albums that start and end a day (RFC 0008, Step 6). It gets the
/// listening history from the store, and finds the ends of the days when they are asked for.
@Observable
@MainActor
final class DayEndsModel {
  private(set) var ends: DayEnds?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the ends shown are of. Ends of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the artists or albums that start and end the days whose plays have times, in
  /// the history of the policy and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The days end no later than the start of its day.
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The ends of another policy are not shown while this one is read.
        ends = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.ends(of: history, subject: subject, now: now)
      guard call == latest else { return }
      ends = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Finds the ends off the main actor.
  @concurrent
  private static func ends(of history: ListeningHistory, subject: RankingSubject, now: Date)
    async -> DayEnds
  {
    history.dayEnds(by: subject, now: now)
  }
}

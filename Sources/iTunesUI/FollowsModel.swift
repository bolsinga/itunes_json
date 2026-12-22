//
//  FollowsModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Observation
import iTunesArchive

/// What artist or album tends to come right after another (RFC 0008, Step 6). It gets the
/// listening history from the store, and counts the pairs when they are asked for.
@Observable
@MainActor
final class FollowsModel {
  private(set) var follows: WhatFollows?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the pairs shown are of. Pairs of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the pairs of artists or albums in the sessions of the days whose plays have times, in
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
        // The pairs of another policy are not shown while this one is read.
        follows = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.follows(of: history, subject: subject, now: now)
      guard call == latest else { return }
      follows = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Counts the pairs off the main actor.
  @concurrent
  private static func follows(of history: ListeningHistory, subject: RankingSubject, now: Date)
    async -> WhatFollows
  {
    history.whatFollows(by: subject, now: now)
  }
}

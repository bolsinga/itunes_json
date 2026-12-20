//
//  LongRunModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Observation
import iTunesArchive

/// The artists or albums that have been played clearly more, or clearly less, over the years (RFC
/// 0008, Step 3). It gets the listening history from the store, and works out the trends from it
/// when they are asked for.
@Observable
@MainActor
public final class LongRunModel {
  public private(set) var longRun: LongRun?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the trends shown are of. Trends of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the trends over the complete periods of the history of the policy and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter alignment: Where the periods are laid.
  /// - Parameter waitMonths: The months after an item was added before it is followed.
  /// - Parameter atLeast: The fewest periods that an item is judged over.
  /// - Parameter now: Today. The periods end no later than the start of its day.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject,
    period: LongRunPeriod, alignment: LongRunAlignment = .latest, waitMonths: Int, atLeast: Int,
    now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The trends of another policy are not shown while this one is read.
        longRun = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.longRun(
        of: history, subject: subject, period: period, alignment: alignment,
        waitMonths: waitMonths, atLeast: atLeast, now: now)
      guard call == latest else { return }
      longRun = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the trends off the main actor.
  @concurrent
  private static func longRun(
    of history: ListeningHistory, subject: RankingSubject, period: LongRunPeriod,
    alignment: LongRunAlignment, waitMonths: Int, atLeast: Int, now: Date
  ) async -> LongRun {
    history.longRun(
      by: subject, period: period, alignment: alignment, waitMonths: waitMonths,
      atLeast: atLeast, now: now)
  }
}

//
//  NextMonthModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Observation
import iTunesArchive

/// The chance that each artist or album is played in the month after the last whole month (RFC
/// 0008, "Next month"). It gets the listening history from the store, and finds the chances when
/// they are asked for.
@Observable
@MainActor
final class NextMonthModel {
  private(set) var chances: MonthChances?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the chances shown are of. Chances of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The chances found of each subject of the shown source, so that going back to one shows it
  /// at once.
  @ObservationIgnored private var found = [RankingSubject: MonthChances]()
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the chances of the artists or albums, in the history of the policy and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet.
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        found = [:]
        shownSource = source
      }
      if let shown = found[subject] {
        chances = shown
        failure = nil
        return
      }
      // The chances of another policy or subject are not shown while these are found.
      chances = nil
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.chances(of: history, subject: subject, now: now)
      guard call == latest else { return }
      found[subject] = shown
      chances = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Finds the chances off the main actor.
  @concurrent
  private static func chances(of history: ListeningHistory, subject: RankingSubject, now: Date)
    async -> MonthChances
  {
    history.monthChances(by: subject, now: now)
  }
}

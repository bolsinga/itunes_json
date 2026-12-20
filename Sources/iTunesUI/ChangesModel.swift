//
//  ChangesModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Observation
import iTunesArchive

/// The artists or albums that are played clearly more, or clearly less, lately than before (RFC
/// 0008, Step 3). It gets the listening history from the store, and works out the changes from it
/// when they are asked for.
@Observable
@MainActor
public final class ChangesModel {
  public private(set) var changes: RisingAndFalling?
  public private(set) var failure: String?
  /// The years that have a dated play, oldest first, which the windows can end with.
  public private(set) var years: [Int] = []

  private let store: ListeningHistoryStore
  /// What the changes shown are of. Changes of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the changes over `days` days in the history of the policy and the archive, against the
  /// baseline.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter ending: The day after the windows, or nil for today. It can be any day.
  /// - Parameter now: Today. The windows end no later than the start of its day.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, days: Int,
    against baseline: ChangeBaseline = .daysBefore, ending: Date? = nil, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The changes of another policy are not shown while this one is read.
        changes = nil
        years = []
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.changes(
        of: history, subject: subject, days: days, baseline: baseline, ending: ending, now: now)
      guard call == latest else { return }
      years = history.years
      changes = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the changes off the main actor.
  @concurrent
  private static func changes(
    of history: ListeningHistory, subject: RankingSubject, days: Int, baseline: ChangeBaseline,
    ending: Date?, now: Date
  ) async -> RisingAndFalling {
    history.risingAndFalling(by: subject, days: days, against: baseline, ending: ending, now: now)
  }
}

//
//  YearToDateModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Observation
import iTunesArchive

/// The plays of each year from January 1 through a day. It gets the listening history from the
/// store, and works out the windows from it when a day is asked for.
@Observable
@MainActor
final class YearToDateModel {
  private(set) var result: YearsToDate?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the result shown is of. A result of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the windows through a day in the history of the policy and the archive.
  /// - Parameter through: The last day of the windows. nil is yesterday.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet, which is today for the default.
  /// - Parameter estimate: Whether to spread the plays that have no time over the days of their
  ///   span, where the snapshots are close enough (RFC 0008, Step 2).
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, through: MonthDay?, now: Date = .now,
    estimate: Bool = false
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The windows of another policy are not shown while this one is read. The estimate is of
        // the same history, so the windows stay until it is worked out.
        result = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let worked = await Self.windows(
        of: history, through: through, now: now, estimate: estimate)
      guard call == latest else { return }
      result = worked
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the windows off the main actor.
  @concurrent
  private static func windows(
    of history: ListeningHistory, through: MonthDay?, now: Date, estimate: Bool
  ) async -> YearsToDate {
    history.yearsToDate(through: through, now: now, estimate: estimate)
  }
}

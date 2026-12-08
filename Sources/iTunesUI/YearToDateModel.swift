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
public final class YearToDateModel {
  public private(set) var result: YearsToDate?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the result shown is of. A result of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the windows through a day in the history of the policy and the archive.
  /// - Parameter through: The last day of the windows. nil is the latest day that a snapshot was
  ///   made after.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today, for the day when no snapshot has a date.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, through: MonthDay?, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The windows of another policy are not shown while this one is read.
        result = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let worked = await Self.windows(of: history, through: through, now: now)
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
  private static func windows(of history: ListeningHistory, through: MonthDay?, now: Date) async
    -> YearsToDate
  {
    history.yearsToDate(through: through, now: now)
  }
}

//
//  MonthGridModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Observation
import iTunesArchive

/// The most played artists or albums of one year, month by month. It gets the listening history
/// from the store, and works out a year from it when the year is asked for.
@Observable
@MainActor
public final class MonthGridModel {
  public private(set) var grid: MonthGrid?
  /// The years that have a dated play, oldest first.
  public private(set) var years: [Int] = []
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the grid shown is of. A grid of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the grid of `year` in the history of the policy and the archive. A year that has no
  /// plays is replaced by the newest year that has.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet, for the month that is marked.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, year: Int, subject: RankingSubject,
    limit: Int, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The grid of another policy is not shown while this one is read.
        grid = nil
        years = []
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let years = history.years
      let shown = years.contains(year) ? year : (years.last ?? year)
      let worked = await Self.grid(of: history, in: shown, subject: subject, limit: limit, now: now)
      guard call == latest else { return }
      self.years = years
      grid = years.isEmpty ? nil : worked
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the grid off the main actor.
  @concurrent
  private static func grid(
    of history: ListeningHistory, in year: Int, subject: RankingSubject, limit: Int, now: Date
  ) async -> MonthGrid {
    history.monthGrid(in: year, by: subject, limit: limit, now: now)
  }
}

//
//  RankingOverTimeModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Observation
import iTunesArchive

/// The most played artists or albums of the whole range, and where each ranked in each year. It
/// gets the listening history from the store, and works out a ranking from it when one is asked
/// for.
@Observable
@MainActor
public final class RankingOverTimeModel {
  public private(set) var ranking: RankingOverTime?
  /// The years that have a dated play, oldest first.
  public private(set) var years: [Int] = []
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the ranking shown is of. A ranking of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the ranking in the history of the policy and the archive. For the months of a year that
  /// has no plays, it shows the newest year that has.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet, for the year that is marked.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, limit: Int,
    scope: RankingScope = .years, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The ranking of another policy is not shown while this one is read.
        ranking = nil
        years = []
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let years = history.years
      var scope = scope
      if case .months(let year) = scope, !years.contains(year), let newest = years.last {
        scope = .months(year: newest)
      }
      let shown = await Self.ranking(
        of: history, subject: subject, limit: limit, scope: scope, now: now)
      guard call == latest else { return }
      self.years = years
      ranking = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the ranking off the main actor.
  @concurrent
  private static func ranking(
    of history: ListeningHistory, subject: RankingSubject, limit: Int, scope: RankingScope,
    now: Date
  ) async -> RankingOverTime {
    history.rankingOverTime(by: subject, limit: limit, scope: scope, now: now)
  }
}

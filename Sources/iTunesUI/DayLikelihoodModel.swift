//
//  DayLikelihoodModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// How much the weekday, the month and the days before change the chance that a day has a play
/// of an artist or album (RFC 0008, Step 4). It gets the listening history from the store, and
/// fits the days when they are asked for.
@Observable
@MainActor
public final class DayLikelihoodModel {
  public private(set) var likelihood: DayLikelihood?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the factors of the artist or album at `index`, over the last `days` days whose plays
  /// have times, or all of them when it is nil.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today, which is not counted, since it is not over.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, index: Int,
    days: Int?, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    do {
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.likelihood(
        of: history, index: index, subject: subject, days: days, now: now)
      guard call == latest else { return }
      likelihood = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Fits the days off the main actor.
  @concurrent
  private static func likelihood(
    of history: ListeningHistory, index: Int, subject: RankingSubject, days: Int?, now: Date
  ) async -> DayLikelihood {
    history.dayLikelihood(of: index, by: subject, days: days, now: now)
  }
}

//
//  DayChanceModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// How likely a day is to have a play of each of the artists or albums played on the most days
/// (RFC 0008, Step 4). It gets the listening history from the store, and works out the chances
/// from it when they are asked for.
@Observable
@MainActor
public final class DayChanceModel {
  public private(set) var chances: DayChances?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the chances shown are of. Chances of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the chances of the `limit` artists or albums played on the most days, over the last
  /// `days` days whose plays have times, or all of them when it is nil.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today, which is not counted, since it is not over.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, days: Int?,
    limit: Int, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The chances of another policy are not shown while this one is read.
        chances = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.chances(
        of: history, subject: subject, days: days, limit: limit, now: now)
      guard call == latest else { return }
      chances = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the chances off the main actor.
  @concurrent
  private static func chances(
    of history: ListeningHistory, subject: RankingSubject, days: Int?, limit: Int, now: Date
  ) async -> DayChances {
    history.dayChances(by: subject, days: days, limit: limit, now: now)
  }
}

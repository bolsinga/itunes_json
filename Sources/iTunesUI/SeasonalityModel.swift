//
//  SeasonalityModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/23/26.
//

import Foundation
import Observation
import iTunesArchive

/// The typical year of the plays: how far each month of the year is from the trend (RFC 0008, Step 3).
/// It gets the listening history from the store, and works out the typical year from it.
@Observable
@MainActor
final class SeasonalityModel {
  private(set) var seasonality: Seasonality?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the typical year shown is of. One of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the typical year of the history in the time zone of the policy. The plays with no time are
  /// part of the months, so the history is all of it, whatever the policy says of the start, since
  /// the span of a play can start before it.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet. Its month is left out.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let policy = ListeningPolicy.all(timeZone: policy.timeZone)
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The typical year of another policy is not shown while this one is read.
        seasonality = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      guard call == latest else { return }
      let worked = await Self.seasonality(of: history, now: now)
      guard call == latest else { return }
      seasonality = worked
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the typical year off the main actor.
  @concurrent
  private static func seasonality(of history: ListeningHistory, now: Date) async -> Seasonality {
    history.seasonality(now: now)
  }
}

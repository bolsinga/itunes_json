//
//  OrderModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Observation
import iTunesArchive

/// Which albums are played in order and which are shuffled (RFC 0008, Step 6). It gets the
/// listening history from the store, and finds the runs of the albums when they are asked for.
@Observable
@MainActor
final class OrderModel {
  private(set) var order: AlbumOrder?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the runs shown are of. Runs of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the runs of the albums in the sessions of the days whose plays have times, in the
  /// history of the policy and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The days end no later than the start of its day.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The runs of another policy are not shown while this one is read.
        order = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.order(of: history, now: now)
      guard call == latest else { return }
      order = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Finds the runs off the main actor.
  @concurrent
  private static func order(of history: ListeningHistory, now: Date) async -> AlbumOrder {
    history.albumOrder(now: now)
  }
}

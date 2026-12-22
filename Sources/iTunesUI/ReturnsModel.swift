//
//  ReturnsModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Observation
import iTunesArchive

/// Which albums are gone back to, which stay, and which peaked once (RFC 0008, Step 5). It gets the
/// listening history from the store, and finds the runs of the albums when they are asked for.
@Observable
@MainActor
final class ReturnsModel {
  private(set) var returns: AlbumReturns?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the albums shown are of. Albums of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the albums that are gone back to over the complete months of the history of the policy
  /// and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The months end no later than the start of its day.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The albums of another policy are not shown while this one is read.
        returns = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.returns(of: history, now: now)
      guard call == latest else { return }
      returns = shown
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
  private static func returns(of history: ListeningHistory, now: Date) async -> AlbumReturns {
    history.albumReturns(now: now)
  }
}

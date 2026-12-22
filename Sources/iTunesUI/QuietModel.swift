//
//  QuietModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Observation
import iTunesArchive

/// How long the albums added during the history are played before they go quiet (RFC 0008, Step
/// 5). It gets the listening history from the store, and follows the albums when they are asked
/// for.
@Observable
@MainActor
final class QuietModel {
  private(set) var quiet: AlbumQuiet?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the curves shown are of. Curves of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows how long the albums are played over the complete months of the history of the policy and
  /// the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The months end no later than the start of its day.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The curves of another policy are not shown while this one is read.
        quiet = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.quiet(of: history, now: now)
      guard call == latest else { return }
      quiet = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Follows the albums off the main actor.
  @concurrent
  private static func quiet(of history: ListeningHistory, now: Date) async -> AlbumQuiet {
    history.albumQuiet(now: now)
  }
}

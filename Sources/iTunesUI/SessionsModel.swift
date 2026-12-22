//
//  SessionsModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Observation
import iTunesArchive

/// The sessions of songs played one after another (RFC 0008, Step 6). It gets the listening history
/// from the store, and finds the sessions when they are asked for.
@Observable
@MainActor
final class SessionsModel {
  private(set) var sessions: ListeningSessions?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the sessions shown are of. Sessions of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the sessions of the days whose plays have times, in the history of the policy and the
  /// archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The days end no later than the start of its day.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The sessions of another policy are not shown while this one is read.
        sessions = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.sessions(of: history, now: now)
      guard call == latest else { return }
      sessions = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Finds the sessions off the main actor.
  @concurrent
  private static func sessions(of history: ListeningHistory, now: Date) async -> ListeningSessions {
    history.sessions(now: now)
  }
}

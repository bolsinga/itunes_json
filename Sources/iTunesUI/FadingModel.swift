//
//  FadingModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import Observation
import iTunesArchive

/// How fast each album added during the history fades (RFC 0008, Step 5). It gets the listening
/// history from the store, and fits the albums when they are asked for.
@Observable
@MainActor
public final class FadingModel {
  public private(set) var fading: AlbumFading?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the fading shown is of. Fading of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows how fast the albums fade over the complete months of the history of the policy and the
  /// archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The months end no later than the start of its day.
  public func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The fading of another policy is not shown while this one is read.
        fading = nil
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.fading(of: history, now: now)
      guard call == latest else { return }
      fading = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Fits the albums off the main actor.
  @concurrent
  private static func fading(of history: ListeningHistory, now: Date) async -> AlbumFading {
    history.albumFading(now: now)
  }
}

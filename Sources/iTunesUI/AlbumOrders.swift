//
//  AlbumOrders.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// The runs of the albums of a listening history, found again only for another history. The Top
/// and Summary reports find the albums played through in them.
@MainActor
final class AlbumOrders {
  private let history: ListeningHistoryStore
  /// The runs of the last history, which a change of the period or the limit uses again.
  private var last: (source: ListeningHistoryStore.Source, order: AlbumOrder)?

  init(history: ListeningHistoryStore) {
    self.history = history
  }

  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The runs end no later than its start.
  func order(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date) async throws
    -> AlbumOrder
  {
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    if let last, last.source == source { return last.order }
    let history = try await history.history(policy: policy, counts: counts)
    let found = await Self.order(of: history, now: now)
    last = (source, found)
    return found
  }

  /// Finds the runs off the main actor.
  @concurrent
  private static func order(of history: ListeningHistory, now: Date) async -> AlbumOrder {
    history.albumOrder(now: now)
  }
}

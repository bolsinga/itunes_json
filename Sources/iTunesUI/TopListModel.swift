//
//  TopListModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Observation
import iTunesArchive

/// The ranked items of an archive for a selection, and the years there are plays in. The albums
/// played through come from the listening history, and the others from the archive.
@Observable
@MainActor
final class TopListModel {
  private(set) var items: [RankedItem] = []
  private(set) var years: [Int] = []
  /// The days that the albums played through cover, or nil for the other measures.
  private(set) var playedThroughDays: PlayedThroughDays?
  private(set) var failure: String?

  private let reader: any ArchiveReading
  private let history: ListeningHistoryStore
  /// The runs of the albums of the last history, which a change of the year or the limit uses
  /// again.
  @ObservationIgnored private var order: (source: ListeningHistoryStore.Source, order: AlbumOrder)?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(reader: any ArchiveReading, history: ListeningHistoryStore) {
    self.reader = reader
    self.history = history
  }

  /// Reads the years and then the items. Returns the selection with a year that has no plays
  /// replaced by all time, and shows the items of that one.
  /// - Parameter policy: The history that the albums played through are found in.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The days of the albums played through end no later than its start.
  @discardableResult
  func load(
    _ selection: TopListSelection, policy: ListeningPolicy, counts: ArchiveCounts?,
    now: Date = .now
  ) async -> TopListSelection {
    latest += 1
    let call = latest
    do {
      let years = try await reader.playYears()
      let valid = selection.valid(in: years)
      let items: [RankedItem]
      let days: PlayedThroughDays?
      if let measure = valid.measure.ranking {
        items = try await reader.top(
          valid.subject, by: measure, in: valid.period, released: valid.released,
          limit: valid.limit)
        days = nil
      } else {
        let order = try await albumOrder(policy: policy, counts: counts, now: now)
        items = try order.mostPlayedThrough(
          in: valid.period, timeZone: policy.timeZone, limit: valid.limit)
        days = try PlayedThroughDays(order: order, period: valid.period, timeZone: policy.timeZone)
      }
      guard call == latest else { return valid }
      self.years = years
      self.items = items
      playedThroughDays = days
      failure = nil
      return valid
    } catch is CancellationError {
      return selection
    } catch {
      guard call == latest else { return selection }
      failure = String(describing: error)
      return selection
    }
  }

  /// The runs of the albums of the history, found again only for another history.
  private func albumOrder(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date)
    async throws -> AlbumOrder
  {
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    if let order, order.source == source { return order.order }
    let history = try await history.history(policy: policy, counts: counts)
    let found = await Self.order(of: history, now: now)
    order = (source, found)
    return found
  }

  /// Finds the runs off the main actor.
  @concurrent
  private static func order(of history: ListeningHistory, now: Date) async -> AlbumOrder {
    history.albumOrder(now: now)
  }
}

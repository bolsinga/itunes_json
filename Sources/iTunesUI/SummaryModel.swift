//
//  SummaryModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import Observation
import iTunesArchive

/// The summary of all time, a year or a month, and the years there are plays in. The totals and
/// rankings come from the archive, and the albums played through from the listening history.
@Observable
@MainActor
final class SummaryModel {
  private(set) var summary: ListeningSummary?
  private(set) var years: [Int] = []
  private(set) var failure: String?

  private let reader: any ArchiveReading
  private let orders: AlbumOrders
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(reader: any ArchiveReading, history: ListeningHistoryStore) {
    self.reader = reader
    orders = AlbumOrders(history: history)
  }

  /// Reads the years and then the summary. Returns the selection with a year that has no plays
  /// replaced by all time, and shows the summary of that one.
  /// - Parameter policy: The history that the albums played through are found in.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: Today. The runs of the albums end no later than its start.
  @discardableResult
  func load(
    _ selection: SummarySelection, policy: ListeningPolicy, counts: ArchiveCounts?,
    now: Date = .now
  ) async -> SummarySelection {
    latest += 1
    let call = latest
    do {
      let years = try await reader.playYears()
      let valid = selection.valid(in: years)
      let order = try await orders.order(policy: policy, counts: counts, now: now)
      let summary = try await ListeningSummary.read(
        from: reader, period: valid.period, top: valid.top, order: order,
        timeZone: policy.timeZone)
      guard call == latest else { return valid }
      self.years = years
      self.summary = summary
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
}

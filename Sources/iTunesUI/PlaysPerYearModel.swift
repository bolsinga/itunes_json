//
//  PlaysPerYearModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Observation
import iTunesArchive

/// The plays of each year of an archive, and when it is asked for, an estimate of the plays that
/// have no time (RFC 0008, Step 2).
@Observable
@MainActor
public final class PlaysPerYearModel {
  public private(set) var years: [YearPlays] = []
  /// The estimate of each year, or nothing when it is not asked for.
  public private(set) var estimates: [Int: YearEstimate] = [:]
  public private(set) var failure: String?

  private let reader: any ArchiveReading
  private let store: ListeningHistoryStore
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  /// - Parameter store: Where the history of the estimate is read. Without one, the model has its
  ///   own.
  public init(reader: any ArchiveReading, store: ListeningHistoryStore? = nil) {
    self.reader = reader
    self.store = store ?? ListeningHistoryStore(reader: reader)
  }

  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history of the estimate again.
  /// - Parameter timeZone: The zone that the years of the estimate are in.
  /// - Parameter estimate: Whether to estimate the plays that have no time. The years then have
  ///   every year that an estimated play falls in, even when none has a date.
  public func load(
    counts: ArchiveCounts? = nil, timeZone: TimeZone = .current, estimate: Bool = false
  ) async {
    latest += 1
    let call = latest
    do {
      let loaded = try await reader.playsPerYear()
      var estimates = [Int: YearEstimate]()
      var years = loaded
      if estimate {
        let history = try await store.history(policy: .all(timeZone: timeZone), counts: counts)
        let estimated = await Self.estimate(of: history)
        estimates = Dictionary(uniqueKeysWithValues: estimated.map { ($0.year, $0) })
        years = Self.merged(loaded, with: estimated)
      }
      guard call == latest else { return }
      self.years = years
      self.estimates = estimates
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Every year of either list, oldest first. A year that the archive has no row for has none.
  static func merged(_ years: [YearPlays], with estimates: [YearEstimate]) -> [YearPlays] {
    var byYear = Dictionary(uniqueKeysWithValues: years.map { ($0.year, $0) })
    for estimate in estimates where byYear[estimate.year] == nil {
      byYear[estimate.year] = YearPlays(year: estimate.year, plays: 0, playTime: 0)
    }
    return byYear.values.sorted { $0.year < $1.year }
  }

  /// Works out the estimate off the main actor.
  @concurrent
  private static func estimate(of history: ListeningHistory) async -> [YearEstimate] {
    history.estimatedYears()
  }
}

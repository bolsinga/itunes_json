//
//  PlaysByMonthModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Observation
import iTunesArchive

/// The plays of one year by month. It reads the listening history once for a policy and an
/// archive, and works out a year from it when the year is asked for.
@Observable
@MainActor
public final class PlaysByMonthModel {
  /// What the history is of. A change of either reads it again.
  private struct Source: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  public private(set) var year: YearMonths?
  /// The years that have a dated play, oldest first.
  public private(set) var years: [Int] = []
  /// The most plays that a month of any year has, for an axis that is the same for every year.
  public private(set) var busiestMonth = 0
  public private(set) var failure: String?

  private let reader: any ArchiveReading
  // Kept for the year that is asked for next. The model does not show it, and it is not small.
  @ObservationIgnored private var history: (source: Source, history: ListeningHistory)?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// Reads the history if the policy or the archive is not the one it has, and shows the months of
  /// `year`. A year that has no plays is replaced by the newest year that has. Returns the year
  /// that is shown, and 0 when no year has plays.
  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history again.
  /// - Parameter now: The time that is not over yet, for the month that is marked.
  @discardableResult
  public func load(policy: ListeningPolicy, counts: ArchiveCounts?, year: Int, now: Date = .now)
    async -> Int
  {
    latest += 1
    let call = latest
    let source = Source(policy: policy, counts: counts)
    do {
      if history?.source != source {
        // The months of another policy are not shown while this one is read.
        self.year = nil
        years = []
        busiestMonth = 0
        history = nil
        let read = try await reader.listeningHistory(policy: policy)
        guard call == latest else { return year }
        history = (source, read)
      }
      guard let history = history?.history else { return year }
      let years = history.years
      let shown = years.contains(year) ? year : (years.last ?? 0)
      let worked = years.isEmpty ? nil : await Self.months(of: history, in: shown, now: now)
      guard call == latest else { return year }
      self.years = years
      self.year = worked?.year
      busiestMonth = worked?.busiest ?? 0
      failure = nil
      return shown
    } catch is CancellationError {
      return year
    } catch {
      guard call == latest else { return year }
      failure = String(describing: error)
      return year
    }
  }

  /// Works out the months off the main actor.
  @concurrent
  private static func months(of history: ListeningHistory, in year: Int, now: Date) async
    -> (year: YearMonths, busiest: Int)
  {
    (history.playsByMonth(in: year, now: now), history.busiestMonth)
  }
}

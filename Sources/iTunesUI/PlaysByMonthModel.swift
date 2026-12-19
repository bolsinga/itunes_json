//
//  PlaysByMonthModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Observation
import iTunesArchive

/// The plays of one year by month. It gets the listening history from the store, and works out a
/// year from it when the year is asked for.
@Observable
@MainActor
public final class PlaysByMonthModel {
  public private(set) var year: YearMonths?
  /// The years that have a dated play, oldest first.
  public private(set) var years: [Int] = []
  /// The most plays that a month of any year has, for an axis that is the same for every year.
  public private(set) var busiestMonth = 0
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the months shown are of. Months of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// Whether the months shown are estimated.
  @ObservationIgnored private var shownEstimate = false
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the months of `year` of the history of the policy and the archive. A year that has no plays is replaced by the newest year that has. Returns the year
  /// that is shown, and 0 when no year has plays.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet, for the month that is marked.
  /// - Parameter estimate: Whether to spread the plays that have no time over the months that they
  ///   were played in (RFC 0008, Step 2). The history is then all of it, whatever the policy says
  ///   of the start, since the span of a play can start before it, and the years are every year that
  ///   has a play, dated or estimated.
  @discardableResult
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, year: Int, now: Date = .now,
    estimate: Bool = false
  ) async -> Int {
    latest += 1
    let call = latest
    let policy = estimate ? ListeningPolicy.all(timeZone: policy.timeZone) : policy
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source || shownEstimate != estimate {
        // The months of another policy are not shown while this one is read.
        self.year = nil
        years = []
        busiestMonth = 0
        shownSource = source
        shownEstimate = estimate
      }
      let history = try await store.history(policy: policy, counts: counts)
      guard call == latest else { return year }
      let worked = await Self.months(of: history, in: year, now: now, estimate: estimate)
      guard call == latest else { return year }
      self.years = worked.years
      self.year = worked.year
      busiestMonth = worked.busiest
      let shown = worked.year?.year ?? 0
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

  /// Works out the months off the main actor: the years, the year that is shown (the newest when
  /// `year` has no plays) and the most that a month of any year has.
  @concurrent
  private static func months(of history: ListeningHistory, in year: Int, now: Date, estimate: Bool)
    async -> (years: [Int], year: YearMonths?, busiest: Int)
  {
    if estimate {
      let all = history.estimatedMonthsByYear(now: now)
      let years = all.map(\.year)
      let shown = all.first { $0.year == year } ?? all.last
      // The top of the axis is a whole number of plays.
      let busiest = all.flatMap(\.months).map { Int($0.totalPlays.rounded(.up)) }.max() ?? 0
      return (years, shown, busiest)
    }
    let years = history.years
    guard !years.isEmpty else { return ([], nil, 0) }
    let shown = years.contains(year) ? year : years[years.count - 1]
    return (years, history.playsByMonth(in: shown, now: now), history.busiestMonth)
  }
}

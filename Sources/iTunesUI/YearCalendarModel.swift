//
//  YearCalendarModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Observation
import iTunesArchive

/// The days of one year with their plays. It gets the listening history from the store, and works out a year from it when the year is asked for.
@Observable
@MainActor
final class YearCalendarModel {
  private(set) var calendar: YearCalendar?
  /// The years that have a dated play, oldest first.
  private(set) var years: [Int] = []
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the calendar shown is of. A calendar of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the days of `year` in the history of the policy and the archive. A year that has no
  /// plays is replaced by the newest year that has.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time that is not over yet, for the day that is marked.
  /// - Parameter estimate: Whether to spread the plays that have no time over the days of their
  ///   span, where the snapshots are close enough (RFC 0008, Step 2).
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, year: Int, now: Date = .now,
    estimate: Bool = false
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The days of another policy are not shown while this one is read. The estimate is of the
        // same history, so the days stay until it is worked out, and the view animates to it.
        calendar = nil
        years = []
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let years = history.years
      let shown = years.contains(year) ? year : (years.last ?? year)
      let worked =
        years.isEmpty ? nil : await Self.days(of: history, in: shown, now: now, estimate: estimate)
      guard call == latest else { return }
      self.years = years
      calendar = worked
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the days off the main actor.
  @concurrent
  private static func days(of history: ListeningHistory, in year: Int, now: Date, estimate: Bool)
    async -> YearCalendar
  {
    history.yearCalendar(of: year, now: now, estimate: estimate)
  }
}

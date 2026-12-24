//
//  AddedCalendarModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// The days of one year with the songs added on each (RFC 0008, Step 7). It gets the history of the
/// songs added from the store, which has all of the time whatever the start of the plays is, and
/// works out a year from it when the year is asked for.
@Observable
@MainActor
final class AddedCalendarModel {
  private(set) var calendar: AddedCalendar?
  /// The years that songs were added in, oldest first.
  private(set) var years: [Int] = []
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the calendar shown is of. A calendar of another source is not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// Whether what is shown leaves out the songs that are no longer in the library.
  @ObservationIgnored private var shownInLibrary = false
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the days of `year` of the songs added to the archive, in the time zone of the policy. A
  /// year that no song was added in is replaced by the newest year that one was. The start of the
  /// policy is not used.
  /// - Parameter counts: What the archive had when the songs were asked for.
  /// - Parameter inLibrary: Whether to leave out the songs that are no longer in the library.
  /// - Parameter now: The time that is not over yet, for the day that is marked.
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, inLibrary: Bool = false, year: Int,
    now: Date = .now
  )
    async
  {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(measure: .additions, policy: policy, counts: counts)
    do {
      if shownSource != source || shownInLibrary != inLibrary {
        // The days of another archive or time zone are not shown while this one is read.
        calendar = nil
        years = []
        shownSource = source
        shownInLibrary = inLibrary
      }
      let history = try await store.history(
        .additions, policy: policy, counts: counts, inLibrary: inLibrary)
      guard call == latest else { return }
      let years = history.years
      let shown = years.contains(year) ? year : (years.last ?? year)
      let worked = years.isEmpty ? nil : await Self.days(of: history, in: shown, now: now)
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
  private static func days(of history: ListeningHistory, in year: Int, now: Date) async
    -> AddedCalendar
  {
    history.addedCalendar(of: year, now: now)
  }
}

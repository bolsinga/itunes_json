//
//  NewOrOldModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// The plays of each year by when their songs were added (RFC 0008, Step 7, "New music or old
/// favorites"), and of each month by whether they were added within the year before ("Discovery
/// and comfort"). It gets the plays of the policy and the songs added from the store, and works
/// out the years and the months from both.
@Observable
@MainActor
final class NewOrOldModel {
  /// The years from the first dated play to the last, oldest first.
  private(set) var years: [YearPlaysByAdded] = []
  /// The months from the first dated play to the last, oldest first.
  private(set) var months: [MonthPlaysByAdded] = []
  /// The plays that have no time, which are in no year.
  private(set) var undated = 0
  /// The year that `now` is in, when it is shown, which is not over.
  private(set) var partialYear: Int?
  /// The start of the month that `now` is in, when it is shown, which is not over.
  private(set) var partialMonth: Date?
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the years shown are of. Years of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the years and the months of the plays of the policy and the archive, by when their
  /// songs were added.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time whose year and month are not over.
  func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The years of another policy or archive are not shown while this one is read.
        years = []
        months = []
        undated = 0
        partialYear = nil
        partialMonth = nil
        shownSource = source
      }
      let plays = try await store.history(policy: policy, counts: counts)
      let additions = try await store.history(.additions, policy: policy, counts: counts)
      guard call == latest else { return }
      let worked = await Self.years(of: plays, added: additions)
      guard call == latest else { return }
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = policy.timeZone
      let thisYear = calendar.component(.year, from: now)
      let thisMonth = calendar.dateInterval(of: .month, for: now)?.start
      years = worked.years
      months = worked.months
      undated = plays.undatedPlays
      partialYear = worked.years.contains { $0.year == thisYear } ? thisYear : nil
      partialMonth = worked.months.contains { $0.month == thisMonth } ? thisMonth : nil
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the years and the months off the main actor.
  @concurrent
  private static func years(of plays: ListeningHistory, added: ListeningHistory) async
    -> (years: [YearPlaysByAdded], months: [MonthPlaysByAdded])
  {
    (plays.playsByWhenAdded(added), plays.monthlyPlaysByWhenAdded(added))
  }
}

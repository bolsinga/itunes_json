//
//  AddedOnThisDateModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// The songs added on one date in each year (RFC 0008, Step 7). It gets the history of the songs
/// added from the store, which has all of the time whatever the start of the plays is, and works out
/// a date from it when the date is asked for.
@Observable
@MainActor
final class AddedOnThisDateModel {
  /// The years that songs were added on the date, oldest first.
  private(set) var years: [DateAdditions] = []
  /// Whether the archive has any songs with a date added, so that a date with none is told apart
  /// from an archive with none.
  private(set) var anyAdded = false
  private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the years shown are of. Years of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// Whether what is shown leaves out the songs that are no longer in the library.
  @ObservationIgnored private var shownInLibrary = false
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// How many albums a year has. A day added in bulk can have hundreds.
  nonisolated static let limit = 10

  /// Shows the songs added on the date, in the time zone of the policy. The start of the policy is
  /// not used.
  /// - Parameter counts: What the archive had when the songs were asked for.
  /// - Parameter inLibrary: Whether to leave out the songs that are no longer in the library.
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, inLibrary: Bool = false, month: Int, day: Int
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(measure: .additions, policy: policy, counts: counts)
    do {
      if shownSource != source || shownInLibrary != inLibrary {
        // The songs of another archive or time zone are not shown while this one is read.
        years = []
        anyAdded = false
        shownSource = source
        shownInLibrary = inLibrary
      }
      let history = try await store.history(
        .additions, policy: policy, counts: counts, inLibrary: inLibrary)
      guard call == latest else { return }
      let shown = await Self.years(of: history, month: month, day: day)
      guard call == latest else { return }
      years = shown
      anyAdded = !history.dates.isEmpty
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the date off the main actor.
  @concurrent
  private static func years(of history: ListeningHistory, month: Int, day: Int) async
    -> [DateAdditions]
  {
    history.addedOn(month: month, day: day, limit: limit)
  }
}

//
//  AddedModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Observation
import iTunesArchive

/// The songs added to the library each year (RFC 0008, Step 7). It gets the history of the songs
/// added from the store, which has all of the time whatever the start of the plays is, and works
/// out the years from it.
@Observable
@MainActor
final class AddedModel {
  /// The years from the first song added to the last, oldest first.
  private(set) var years: [YearAdditions] = []
  /// The songs added this year so far, and by this date last year.
  private(set) var soFar: AdditionsSoFar?
  /// The songs that are no longer in the library, which are counted unless `inLibrary`.
  private(set) var gone = 0
  /// Whether the years shown leave out the songs that are no longer in the library.
  private(set) var inLibrary = false
  /// The measure of the history that is shown, which the words come from. It is nil until one is.
  private(set) var measure: ListeningMeasure?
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

  /// Shows the years of the songs added to the archive, in the time zone of the policy. The start
  /// of the policy is not used.
  /// - Parameter counts: What the archive had when the songs were asked for.
  /// - Parameter inLibrary: Whether to leave out the songs that are no longer in the library.
  /// - Parameter now: The time that "so far this year" is until.
  func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, inLibrary: Bool = false, now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(
      measure: .additions, policy: policy, counts: counts)
    do {
      if shownSource != source || shownInLibrary != inLibrary {
        // The years of another archive or time zone are not shown while this one is read.
        years = []
        soFar = nil
        gone = 0
        measure = nil
        shownSource = source
        shownInLibrary = inLibrary
      }
      let history = try await store.history(
        .additions, policy: policy, counts: counts, inLibrary: inLibrary)
      guard call == latest else { return }
      let worked = await Self.years(of: history, now: now)
      guard call == latest else { return }
      years = worked.years
      soFar = worked.soFar
      gone = history.songsGone
      self.inLibrary = inLibrary
      measure = history.measure
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the years off the main actor.
  @concurrent
  private static func years(of history: ListeningHistory, now: Date) async -> (
    years: [YearAdditions], soFar: AdditionsSoFar?
  ) {
    (history.yearsAdded(), history.addedSoFar(now: now))
  }
}

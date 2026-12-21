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
/// favorites"). It gets the plays of the policy and the songs added from the store, and works out
/// the years from both.
@Observable
@MainActor
public final class NewOrOldModel {
  /// The years from the first dated play to the last, oldest first.
  public private(set) var years: [YearPlaysByAdded] = []
  /// The plays that have no time, which are in no year.
  public private(set) var undated = 0
  /// The year that `now` is in, when it is shown, which is not over.
  public private(set) var partialYear: Int?
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the years shown are of. Years of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// Shows the years of the plays of the policy and the archive, by when their songs were added.
  /// - Parameter counts: What the archive had when the plays were asked for.
  /// - Parameter now: The time whose year is not over.
  public func load(policy: ListeningPolicy, counts: ArchiveCounts?, now: Date = .now) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // The years of another policy or archive are not shown while this one is read.
        years = []
        undated = 0
        partialYear = nil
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
      years = worked
      undated = plays.undatedPlays
      partialYear = worked.contains { $0.year == thisYear } ? thisYear : nil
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
  private static func years(of plays: ListeningHistory, added: ListeningHistory) async
    -> [YearPlaysByAdded]
  {
    plays.playsByWhenAdded(added)
  }
}

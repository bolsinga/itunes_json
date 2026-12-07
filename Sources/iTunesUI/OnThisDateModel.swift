//
//  OnThisDateModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Observation
import iTunesArchive

/// What was played on one date in each year. It gets the listening history from the store, and
/// works out a date from it when the date is asked for.
@Observable
@MainActor
public final class OnThisDateModel {
  /// The years of the history, oldest first.
  public private(set) var years: [DatePlays] = []
  public private(set) var failure: String?

  private let store: ListeningHistoryStore
  /// What the years shown are of. Years of another source are not shown.
  @ObservationIgnored private var shownSource: ListeningHistoryStore.Source?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(store: ListeningHistoryStore) {
    self.store = store
  }

  /// How many artists, albums or songs a year has.
  public nonisolated static let limit = 5

  /// Shows what was played on the date, in the history of the policy and the archive.
  /// - Parameter counts: What the archive had when the plays were asked for.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, month: Int, day: Int, subject: RankingSubject
  ) async {
    latest += 1
    let call = latest
    let source = ListeningHistoryStore.Source(policy: policy, counts: counts)
    do {
      if shownSource != source {
        // What was played under another policy is not shown while this one is read.
        years = []
        shownSource = source
      }
      let history = try await store.history(policy: policy, counts: counts)
      let shown = await Self.years(of: history, month: month, day: day, subject: subject)
      guard call == latest else { return }
      years = shown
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
  private static func years(
    of history: ListeningHistory, month: Int, day: Int, subject: RankingSubject
  ) async -> [DatePlays] {
    history.playsOn(month: month, day: day, by: subject, limit: limit)
  }
}

//
//  RankingOverTimeModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation
import Observation
import iTunesArchive

/// The most played artists or albums of the whole range, and where each ranked in each year. It
/// reads the listening history once for a policy and an archive, and works out a ranking from it
/// when one is asked for.
@Observable
@MainActor
public final class RankingOverTimeModel {
  /// What the history is of. A change of either reads it again.
  private struct Source: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  public private(set) var ranking: RankingOverTime?
  public private(set) var failure: String?

  private let reader: any ArchiveReading
  @ObservationIgnored private var history: (source: Source, history: ListeningHistory)?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// Reads the history if the policy or the archive is not the one it has, and shows the ranking.
  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history again.
  /// - Parameter now: The time that is not over yet, for the year that is marked.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, subject: RankingSubject, limit: Int,
    now: Date = .now
  ) async {
    latest += 1
    let call = latest
    let source = Source(policy: policy, counts: counts)
    do {
      if history?.source != source {
        // The ranking of another policy is not shown while this one is read.
        ranking = nil
        history = nil
        let read = try await reader.listeningHistory(policy: policy)
        guard call == latest else { return }
        history = (source, read)
      }
      guard let history = history?.history else { return }
      let shown = await Self.ranking(of: history, subject: subject, limit: limit, now: now)
      guard call == latest else { return }
      ranking = shown
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }

  /// Works out the ranking off the main actor.
  @concurrent
  private static func ranking(
    of history: ListeningHistory, subject: RankingSubject, limit: Int, now: Date
  ) async -> RankingOverTime {
    history.rankingOverTime(by: subject, limit: limit, now: now)
  }
}

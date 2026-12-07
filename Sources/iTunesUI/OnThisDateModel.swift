//
//  OnThisDateModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation
import Observation
import iTunesArchive

/// What was played on one date in each year. It reads the listening history once for a policy and
/// an archive, and works out a date from it when the date is asked for.
@Observable
@MainActor
public final class OnThisDateModel {
  /// What the history is of. A change of either reads it again.
  private struct Source: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The years of the history, oldest first.
  public private(set) var years: [DatePlays] = []
  public private(set) var failure: String?

  private let reader: any ArchiveReading
  @ObservationIgnored private var history: (source: Source, history: ListeningHistory)?
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// How many artists, albums or songs a year has.
  public nonisolated static let limit = 5

  /// Reads the history if the policy or the archive is not the one it has, and shows what was
  /// played on the date.
  /// - Parameter counts: What the archive had when the plays were asked for. A change of it reads
  ///   the history again.
  public func load(
    policy: ListeningPolicy, counts: ArchiveCounts?, month: Int, day: Int, subject: RankingSubject
  ) async {
    latest += 1
    let call = latest
    let source = Source(policy: policy, counts: counts)
    do {
      if history?.source != source {
        // What was played under another policy is not shown while this one is read.
        years = []
        history = nil
        let read = try await reader.listeningHistory(policy: policy)
        guard call == latest else { return }
        history = (source, read)
      }
      guard let history = history?.history else { return }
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

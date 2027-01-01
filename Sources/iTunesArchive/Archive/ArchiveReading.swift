//
//  ArchiveReading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// The questions an archive answers.
package protocol ArchiveReading: Sendable {
  func counts() async throws -> ArchiveCounts
  /// The artists, albums or songs that were played the most, by count or by time, the most first.
  /// With `released`, only the plays of the songs whose year is that one count.
  func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, released: Int?,
    limit: Int
  ) async throws -> [RankedItem]
  /// The years from the first play to the last, oldest first.
  func playYears() async throws -> [Int]
  /// The plays, play time and snapshots of each year from the first play or snapshot to the last,
  /// oldest first. A year with none is 0.
  func playsPerYear() async throws -> [YearPlays]
  /// The plays and play time of a year, or of one month, 1 to 12, of it.
  func plays(in year: Int, month: Int?) async throws -> PeriodPlays
  /// The plays, play time and artists of all time, a year or a month.
  func totals(in period: PlayPeriod) async throws -> PeriodTotals
  /// The plays that the policy gives, as the columns that the analyses of RFC 0008 read. They are
  /// read in one transaction, so they are one state of the archive.
  func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory
  /// The songs of the library at the dates they were added, as a history of
  /// `ListeningMeasure.additions` with a row for each song, for the analyses of RFC 0008, Step 7.
  /// It has all of the history, whatever the start of the plays is, and its days are in
  /// `timeZone`. It is read in one transaction.
  func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory
  /// Lets go of the file, which a caller does before the file is replaced. A question after this
  /// opens it again.
  func close() async
}

extension ArchiveReading {
  package func close() async {}

  /// No plays, for a reader that has none.
  package func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory {
    ListeningHistory(policy: policy)
  }

  /// No plays, for a reader that has none.
  package func plays(in year: Int, month: Int?) async throws -> PeriodPlays {
    PeriodPlays(year: year, month: month, plays: 0, playTime: 0)
  }

  /// No plays, for a reader that has none.
  package func totals(in period: PlayPeriod) async throws -> PeriodTotals {
    PeriodTotals(period: period, plays: 0, playTime: 0, artists: 0)
  }

  /// No songs, for a reader that has none.
  package func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory {
    ListeningHistory(policy: .all(timeZone: timeZone), measure: .additions)
  }

  /// The most played, of the songs of every year.
  package func top(
    _ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, limit: Int
  ) async throws -> [RankedItem] {
    try await top(subject, by: measure, in: period, released: nil, limit: limit)
  }

  /// The most played, by the number of plays.
  package func top(_ subject: RankingSubject, in period: PlayPeriod, limit: Int) async throws
    -> [RankedItem]
  {
    try await top(subject, by: .plays, in: period, limit: limit)
  }
}

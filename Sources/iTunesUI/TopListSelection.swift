//
//  TopListSelection.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import iTunesArchive

/// What the top list shows: a subject, a period and how many. It is built from what `@SceneStorage`
/// keeps, so any value can be one that no longer fits.
public struct TopListSelection: Hashable, Sendable {
  public static let limits = [10, 25, 50, 100]
  public static let defaultLimit = 25

  public var subject: RankingSubject
  /// 0 is all time, and any other value is a year.
  public var year: Int
  public var limit: Int

  public init(subject: RankingSubject, year: Int, limit: Int) {
    self.subject = subject
    self.year = year
    self.limit = limit
  }

  /// The stored values. A subject that is not one, and a limit that is not offered, are replaced.
  public init(subject: String, year: Int, limit: Int) {
    self.init(
      subject: RankingSubject(rawValue: subject) ?? .artist, year: max(year, 0),
      limit: Self.limits.contains(limit) ? limit : Self.defaultLimit)
  }

  public var period: PlayPeriod { year == 0 ? .allTime : .year(year) }

  /// The same selection, for all time if its year is not one with plays.
  public func valid(in years: [Int]) -> TopListSelection {
    var result = self
    if year != 0, !years.contains(year) { result.year = 0 }
    return result
  }

  /// For example "Top 25 artists of 2024", or "Top 10 songs of all time".
  public var title: String {
    let subjects =
      switch subject {
      case .artist: "artists"
      case .album: "albums"
      case .song: "songs"
      }
    return "Top \(limit) \(subjects) of \(year == 0 ? "all time" : String(year))"
  }
}

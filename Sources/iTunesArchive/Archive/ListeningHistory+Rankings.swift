//
//  ListeningHistory+Rankings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// How an item ranked in one year.
public struct YearRank: Sendable, Hashable, Identifiable {
  public var year: Int
  /// The place among all the items of the year, 1 for the most played, or nil when the item has no
  /// dated play that year.
  public var rank: Int?
  /// The dated plays of the item that year.
  public var plays: Int

  public var id: Int { year }

  public init(year: Int, rank: Int?, plays: Int) {
    self.year = year
    self.rank = rank
    self.plays = plays
  }
}

/// An artist or album of the most played of the whole range, and where it ranked in each year.
public struct RankedOverTime: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The dated plays over the whole range.
  public var totalPlays: Int
  /// One for each year of `RankingOverTime.years`, oldest first.
  public var ranks: [YearRank]

  public init(id: Int, title: String, artist: String?, totalPlays: Int, ranks: [YearRank]) {
    self.id = id
    self.title = title
    self.artist = artist
    self.totalPlays = totalPlays
    self.ranks = ranks
  }
}

/// A year of the range, and the share of its plays that have no time.
public struct RankingYear: Sendable, Hashable, Identifiable {
  public var year: Int
  /// 0 to 1. The plays that have no time are in no rank, so a year with a large share can rank
  /// differently with all its plays.
  public var undatedShare: Double

  public var id: Int { year }

  public init(year: Int, undatedShare: Double) {
    self.year = year
    self.undatedShare = undatedShare
  }
}

/// The most played artists or albums of the whole range, and the place each had in each year.
public struct RankingOverTime: Sendable, Hashable {
  public var subject: RankingSubject
  /// Every year from the first with a dated play to the last, oldest first.
  public var years: [RankingYear]
  /// The most played of the whole range, the most first.
  public var items: [RankedOverTime]
  /// The last year, when it is not over yet.
  public var partialYear: Int?

  public init(
    subject: RankingSubject, years: [RankingYear], items: [RankedOverTime], partialYear: Int?
  ) {
    self.subject = subject
    self.years = years
    self.items = items
    self.partialYear = partialYear
  }
}

extension ListeningHistory {
  /// The `limit` most played artists or albums of the whole range, with the place of each among all
  /// the artists or albums of each year. Only the dated plays are counted. Equal plays are ordered
  /// by the title, then by the index, so the order is always the same.
  /// - Parameter now: The time that is not over yet. When it is in the last year, that year is
  ///   `partialYear`.
  public func rankingOverTime(by subject: RankingSubject, limit: Int, now: Date = .now)
    -> RankingOverTime
  {
    guard limit > 0, let first = years.first, let last = years.last else {
      return RankingOverTime(subject: subject, years: [], items: [], partialYear: nil)
    }
    let calendar = calendar

    // The most played of the whole range.
    var totals = [Int](repeating: 0, count: itemCount(of: subject))
    for row in 0..<count { totals[key(of: songIndices[row], by: subject)] += 1 }
    let leaders = totals.indices.filter { totals[$0] > 0 }
      .sorted { isBefore($0, plays: totals[$0], $1, plays: totals[$1], by: subject) }
      .prefix(limit)

    // The dated plays of each item of each year, and the place among all the items of the year.
    var ranks = leaders.map { _ in [YearRank]() }
    var yearInfos = [RankingYear]()
    for year in first...last {
      let rows =
        firstRow(
          notBefore: startOfYear(year, in: calendar))..<firstRow(
          notBefore: startOfYear(year + 1, in: calendar))
      var plays = [Int: Int]()
      for row in rows { plays[key(of: songIndices[row], by: subject), default: 0] += 1 }
      for (position, leader) in leaders.enumerated() {
        let own = plays[leader] ?? 0
        let rank: Int? =
          own == 0
          ? nil
          : 1
            + plays.reduce(0) { before, other in
              before
                + (isBefore(other.key, plays: other.value, leader, plays: own, by: subject) ? 1 : 0)
            }
        ranks[position].append(YearRank(year: year, rank: rank, plays: own))
      }
      yearInfos.append(
        RankingYear(year: year, undatedShare: undatedShare(of: year, in: calendar)))
    }

    let items = leaders.enumerated().map { position, leader in
      let item = self.item(at: leader, plays: totals[leader], by: subject)
      return RankedOverTime(
        id: leader, title: item.title, artist: item.artist, totalPlays: totals[leader],
        ranks: ranks[position])
    }
    let thisYear = calendar.component(.year, from: now)
    return RankingOverTime(
      subject: subject, years: yearInfos, items: items,
      partialYear: thisYear == last && now < startOfYear(last + 1, in: calendar) ? last : nil)
  }

  private func itemCount(of subject: RankingSubject) -> Int {
    switch subject {
    case .artist: artists.count
    case .album: albums.count
    case .song: songs.count
    }
  }

  private func key(of song: Int, by subject: RankingSubject) -> Int {
    switch subject {
    case .artist: songs[song].artist
    case .album: songs[song].album
    case .song: song
    }
  }

  private func title(of index: Int, by subject: RankingSubject) -> String {
    switch subject {
    case .artist: artists[index]
    case .album: albums[index].name
    case .song: songs[index].name
    }
  }

  /// Whether one item comes before another: more plays first, then the title, then the index.
  private func isBefore(
    _ lhs: Int, plays lhsPlays: Int, _ rhs: Int, plays rhsPlays: Int, by subject: RankingSubject
  ) -> Bool {
    if lhsPlays != rhsPlays { return lhsPlays > rhsPlays }
    let lhsTitle = title(of: lhs, by: subject)
    let rhsTitle = title(of: rhs, by: subject)
    if lhsTitle != rhsTitle { return lhsTitle < rhsTitle }
    return lhs < rhs
  }
}

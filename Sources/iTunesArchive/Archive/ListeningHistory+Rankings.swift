//
//  ListeningHistory+Rankings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// What a ranking is over: the years of the whole range, or the months of one year.
public enum RankingScope: Sendable, Hashable {
  case years
  case months(year: Int)
}

/// A year of the range, or a month of a year, which is a period of a ranking.
public struct RankingPeriod: Sendable, Hashable, Identifiable {
  public var year: Int
  /// 1 for January to 12 for December, or nil for a whole year.
  public var month: Int?
  /// 0 to 1. The plays that have no time are in no rank, so a period with a large share can rank
  /// differently with all its plays.
  public var undatedShare: Double

  public var id: Int { year * 100 + (month ?? 0) }
  /// Where the period is on the axis of its chart: the month of a month, the year of a year.
  public var position: Int { month ?? year }

  public init(year: Int, month: Int? = nil, undatedShare: Double) {
    self.year = year
    self.month = month
    self.undatedShare = undatedShare
  }
}

/// How an item ranked in one period.
public struct PeriodRank: Sendable, Hashable, Identifiable {
  public var year: Int
  /// 1 for January to 12 for December, or nil for a whole year.
  public var month: Int?
  /// The place among all the items of the period, 1 for the most played, or nil when the item has
  /// no dated play in it.
  public var rank: Int?
  /// The dated plays of the item in the period.
  public var plays: Int

  public var id: Int { year * 100 + (month ?? 0) }
  public var position: Int { month ?? year }

  public init(year: Int, month: Int? = nil, rank: Int?, plays: Int) {
    self.year = year
    self.month = month
    self.rank = rank
    self.plays = plays
  }
}

/// An artist or album of the most played of the range, and where it ranked in each period.
public struct RankedOverTime: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The dated plays over the whole range.
  public var totalPlays: Int
  /// One for each of `RankingOverTime.periods`, oldest first.
  public var ranks: [PeriodRank]

  public init(id: Int, title: String, artist: String?, totalPlays: Int, ranks: [PeriodRank]) {
    self.id = id
    self.title = title
    self.artist = artist
    self.totalPlays = totalPlays
    self.ranks = ranks
  }
}

/// The most played artists or albums of the range, and the place each had in each period.
public struct RankingOverTime: Sendable, Hashable {
  public var subject: RankingSubject
  public var scope: RankingScope
  /// Every year from the first with a dated play to the last, or the 12 months of the year,
  /// oldest first.
  public var periods: [RankingPeriod]
  /// The most played of the range, the most first.
  public var items: [RankedOverTime]
  /// The last period, when it is not over yet.
  public var partialPeriod: RankingPeriod?

  public init(
    subject: RankingSubject, scope: RankingScope = .years, periods: [RankingPeriod],
    items: [RankedOverTime], partialPeriod: RankingPeriod?
  ) {
    self.subject = subject
    self.scope = scope
    self.periods = periods
    self.items = items
    self.partialPeriod = partialPeriod
  }
}

extension ListeningHistory {
  /// The `limit` most played artists or albums of the range, with the place of each among all the
  /// artists or albums of each period. Only the dated plays are counted. Equal plays are ordered
  /// by the title, then by the index, so the order is always the same.
  /// - Parameter scope: The years of the whole range, where the most played are those of the
  ///   whole range, or the 12 months of a year, where they are those of the year.
  /// - Parameter now: The time that is not over yet. The period that it is in is `partialPeriod`.
  public func rankingOverTime(
    by subject: RankingSubject, limit: Int, scope: RankingScope = .years, now: Date = .now
  ) -> RankingOverTime {
    let calendar = calendar
    var periods = [(period: RankingPeriod, rows: Range<Int>, start: Date, end: Date)]()
    let range: Range<Int>
    switch scope {
    case .years:
      if let first = years.first, let last = years.last {
        for year in first...last {
          let start = startOfYear(year, in: calendar)
          let end = startOfYear(year + 1, in: calendar)
          periods.append(
            (
              RankingPeriod(year: year, undatedShare: 0),
              firstRow(notBefore: start)..<firstRow(notBefore: end), start, end
            ))
        }
      }
      range = 0..<count
    case .months(let year):
      var row = firstRow(notBefore: startOfYear(year, in: calendar))
      let yearStart = row
      for month in 1...12 {
        let start = startOfMonth(year, month, in: calendar)
        let end =
          month == 12
          ? startOfYear(year + 1, in: calendar) : startOfMonth(year, month + 1, in: calendar)
        let next = firstRow(notBefore: end, from: row)
        periods.append(
          (RankingPeriod(year: year, month: month, undatedShare: 0), row..<next, start, end))
        row = next
      }
      range = yearStart..<row
    }
    guard limit > 0, !range.isEmpty else {
      return RankingOverTime(
        subject: subject, scope: scope, periods: [], items: [], partialPeriod: nil)
    }

    // The most played of the range.
    var totals = [Int](repeating: 0, count: itemCount(of: subject))
    for row in range { totals[key(of: songIndices[row], by: subject)] += 1 }
    let leaders = totals.indices.filter { totals[$0] > 0 }
      .sorted { isBefore($0, plays: totals[$0], $1, plays: totals[$1], by: subject) }
      .prefix(limit)

    // The dated plays of each item of each period, and the place among all the items of it.
    var ranks = leaders.map { _ in [PeriodRank]() }
    var shown = [RankingPeriod]()
    for entry in periods {
      var plays = [Int: Int]()
      for row in entry.rows { plays[key(of: songIndices[row], by: subject), default: 0] += 1 }
      for (position, leader) in leaders.enumerated() {
        let own = plays[leader] ?? 0
        // The title of the others is only compared when their plays are the same.
        let rank: Int? =
          own == 0
          ? nil
          : 1
            + plays.reduce(0) { before, other in
              before
                + (other.value > own
                  || (other.value == own
                    && isBefore(other.key, plays: other.value, leader, plays: own, by: subject))
                  ? 1 : 0)
            }
        ranks[position].append(
          PeriodRank(year: entry.period.year, month: entry.period.month, rank: rank, plays: own))
      }
      var period = entry.period
      period.undatedShare = undatedShare(of: entry.rows)
      shown.append(period)
    }

    let items = leaders.enumerated().map { position, leader in
      let item = self.item(at: leader, plays: totals[leader], by: subject)
      return RankedOverTime(
        id: leader, title: item.title, artist: item.artist, totalPlays: totals[leader],
        ranks: ranks[position])
    }
    let partial = zip(periods, shown).first { $0.0.start <= now && now < $0.0.end }?.1
    return RankingOverTime(
      subject: subject, scope: scope, periods: shown, items: items, partialPeriod: partial)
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

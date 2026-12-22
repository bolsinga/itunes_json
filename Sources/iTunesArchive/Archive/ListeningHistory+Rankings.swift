//
//  ListeningHistory+Rankings.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

extension ListeningHistory {
  /// The `limit` most played artists or albums of the range, with the place of each among all the
  /// artists or albums of each period. Only the dated plays are counted. Equal plays are ordered
  /// by the title, then by the index, so the order is always the same.
  /// - Parameter scope: The years of the whole range, where the most played are those of the
  ///   whole range, or the 12 months of a year, where they are those of the year.
  /// - Parameter now: The time that is not over yet. The period that it is in is `partialPeriod`.
  package func rankingOverTime(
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
      let months = monthRanges(of: year, in: calendar)
      for (offset, month) in months.enumerated() {
        periods.append(
          (
            RankingPeriod(year: year, month: offset + 1, undatedShare: 0), month.rows, month.start,
            month.end
          ))
      }
      range = months[0].rows.lowerBound..<months[11].rows.upperBound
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

  func itemCount(of subject: RankingSubject) -> Int {
    switch subject {
    case .artist: artists.count
    case .album: albums.count
    case .song: songs.count
    }
  }

  package func key(of song: Int, by subject: RankingSubject) -> Int {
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
  func isBefore(
    _ lhs: Int, plays lhsPlays: Int, _ rhs: Int, plays rhsPlays: Int, by subject: RankingSubject
  ) -> Bool {
    if lhsPlays != rhsPlays { return lhsPlays > rhsPlays }
    let lhsTitle = title(of: lhs, by: subject)
    let rhsTitle = title(of: rhs, by: subject)
    if lhsTitle != rhsTitle { return lhsTitle < rhsTitle }
    return lhs < rhs
  }
}

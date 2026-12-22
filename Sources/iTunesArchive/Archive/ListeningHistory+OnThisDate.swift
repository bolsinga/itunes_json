//
//  ListeningHistory+OnThisDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import Foundation

extension ListeningHistory {
  /// What was played on a month and day in each year of the history, oldest year first. A year
  /// with no play on the date is there with none. A year that has no such date (February 29) is
  /// not.
  /// - Parameter limit: How many artists, albums or songs a year has.
  package func playsOn(month: Int, day: Int, by subject: RankingSubject, limit: Int) -> [DatePlays]
  {
    guard let first = years.first, let last = years.last else { return [] }
    let calendar = calendar
    return (first...last).compactMap { year in
      let components = DateComponents(year: year, month: month, day: day)
      // The calendar moves a date that does not exist to the next one, so it is checked.
      guard let start = calendar.date(from: components),
        calendar.dateComponents([.month, .day], from: start)
          == DateComponents(month: month, day: day),
        let end = calendar.date(byAdding: .day, value: 1, to: start)
      else { return nil }
      let rows = firstRow(notBefore: start)..<firstRow(notBefore: end)
      return DatePlays(
        year: year, plays: rows.count, items: top(of: rows, by: subject, limit: limit),
        undatedShare: undatedShare(of: year, in: calendar))
    }
  }

  package func undatedShare(of year: Int, in calendar: Calendar) -> Double {
    undatedShare(
      of: firstRow(
        notBefore: startOfYear(year, in: calendar))..<firstRow(
          notBefore: startOfYear(year + 1, in: calendar)))
  }

  /// The share, 0 to 1, of the plays of some rows that have no time.
  package func undatedShare(of rows: Range<Int>) -> Double {
    let undated = plays[rows].reduce(0) { $0 + $1 - 1 }
    let total = rows.count + undated
    return total == 0 ? 0 : Double(undated) / Double(total)
  }

  /// The most played in some rows. Ties go to the title, then to the index, so the order is the
  /// same every time.
  private func top(of rows: Range<Int>, by subject: RankingSubject, limit: Int) -> [DatePlay] {
    var counts = [Int: Int]()
    for row in rows {
      let song = songs[songIndices[row]]
      let index =
        switch subject {
        case .artist: song.artist
        case .album: song.album
        case .song: songIndices[row]
        }
      counts[index, default: 0] += 1
    }
    return counts.map { item(at: $0.key, plays: $0.value, by: subject) }
      .sorted { ($1.plays, $0.title, $0.id) < ($0.plays, $1.title, $1.id) }
      .prefix(max(limit, 0)).map { $0 }
  }

  package func item(at index: Int, plays: Int, by subject: RankingSubject) -> DatePlay {
    switch subject {
    case .artist:
      return DatePlay(id: index, title: artists[index], plays: plays)
    case .album:
      let album = albums[index]
      return DatePlay(
        id: index, title: album.name, artist: album.compilation ? nil : artists[album.owner],
        plays: plays)
    case .song:
      let song = songs[index]
      return DatePlay(
        id: index, title: song.name, artist: artists[song.artist], album: albums[song.album].name,
        plays: plays)
    }
  }
}

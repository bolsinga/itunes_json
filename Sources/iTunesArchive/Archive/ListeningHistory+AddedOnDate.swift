//
//  ListeningHistory+AddedOnDate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

extension ListeningHistory {
  /// The songs added on a month and day in each year, oldest year first, for the years that added
  /// any on it. A day is in the time zone of the policy. Each row of a history of
  /// `ListeningMeasure.additions` is a song.
  /// - Parameter limit: How many albums a year has. Ties go to the title, then to the index, so
  ///   the order is the same every time.
  package func addedOn(month: Int, day: Int, limit: Int) -> [DateAdditions] {
    guard let first = years.first, let last = years.last else { return [] }
    let calendar = calendar
    let bulk = Set(bulkDays().map(\.day))
    return (first...last).compactMap { year in
      let components = DateComponents(year: year, month: month, day: day)
      // The calendar moves a date that does not exist to the next one, so it is checked.
      guard let start = calendar.date(from: components),
        calendar.dateComponents([.month, .day], from: start)
          == DateComponents(month: month, day: day),
        let end = calendar.date(byAdding: .day, value: 1, to: start)
      else { return nil }
      let rows = firstRow(notBefore: start)..<firstRow(notBefore: end)
      guard !rows.isEmpty else { return nil }
      var counts = [Int: Int]()
      for row in rows { counts[songs[songIndices[row]].album, default: 0] += 1 }
      let albums = counts.map { index, songs in
        let album = self.albums[index]
        return AddedAlbum(
          id: index, title: album.name, artist: album.compilation ? nil : artists[album.owner],
          songs: songs)
      }
      .sorted { ($1.songs, $0.title, $0.id) < ($0.songs, $1.title, $1.id) }
      return DateAdditions(
        year: year, songs: rows.count, albumCount: counts.count,
        albums: Array(albums.prefix(max(limit, 0))),
        bulk: bulk.contains(calendar.startOfDay(for: start)))
    }
  }
}

//
//  ListeningHistory+AddedMonths.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

extension ListeningHistory {
  /// The songs added in each month of a year, the albums and artists whose first song was, and the
  /// songs of the days added in bulk (`bulkDays()`). A month is in the time zone of the policy. Each
  /// row of a history of `ListeningMeasure.additions` is a song.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`, when it is in the
  ///   year.
  package func addedMonths(of year: Int, now: Date = .now) -> AddedMonths {
    let calendar = calendar
    let bulk = bulkDays()
    var row = firstRow(notBefore: startOfYear(year, in: calendar))
    // An album or an artist is new in a month when none of its songs was added before.
    var seenAlbums = Set<Int>()
    var seenArtists = Set<Int>()
    for index in 0..<row {
      let song = songs[songIndices[index]]
      seenAlbums.insert(song.album)
      seenArtists.insert(song.artist)
    }
    let months = (1...12).map { month in
      let start =
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? .distantPast
      let next = calendar.date(byAdding: .month, value: 1, to: start) ?? .distantFuture
      let end = firstRow(notBefore: next, from: row)
      var albums = 0
      var newArtists = 0
      var duration = 0
      for index in row..<end {
        let song = songs[songIndices[index]]
        duration += song.duration
        if seenAlbums.insert(song.album).inserted { albums += 1 }
        if seenArtists.insert(song.artist).inserted { newArtists += 1 }
      }
      defer { row = end }
      let days = bulk.filter { start <= $0.day && $0.day < next }
      return MonthAdditions(
        month: month, start: start, songs: end - row, albums: albums, newArtists: newArtists,
        duration: duration, bulkSongs: days.reduce(0) { $0 + $1.songs }, bulkDays: days.count)
    }
    let nowParts = calendar.dateComponents([.year, .month], from: now)
    let firstParts = dates.first.map { calendar.dateComponents([.year, .month], from: $0) }
    return AddedMonths(
      year: year, months: months, partialMonth: nowParts.year == year ? nowParts.month : nil,
      firstMonth: firstParts?.year == year ? firstParts?.month : nil)
  }
}

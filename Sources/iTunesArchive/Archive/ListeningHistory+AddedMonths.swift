//
//  ListeningHistory+AddedMonths.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The songs added in a month (RFC 0008, Step 7), and the albums and artists that came with them.
public struct MonthAdditions: Sendable, Hashable, Identifiable {
  /// 1 for January to 12 for December.
  public var month: Int
  /// The start of the month in the time zone of the history.
  public var start: Date
  public var songs: Int
  /// The albums whose first song was added in the month.
  public var albums: Int
  /// The artists whose first song was added in the month.
  public var newArtists: Int
  /// The length of the songs added, in milliseconds.
  public var duration: Int
  /// The songs of `songs` that were added on a day in bulk.
  public var bulkSongs: Int
  /// The days of the month that songs were added in bulk on.
  public var bulkDays: Int

  public var id: Int { month }

  public init(
    month: Int, start: Date, songs: Int, albums: Int, newArtists: Int, duration: Int,
    bulkSongs: Int = 0, bulkDays: Int = 0
  ) {
    self.month = month
    self.start = start
    self.songs = songs
    self.albums = albums
    self.newArtists = newArtists
    self.duration = duration
    self.bulkSongs = bulkSongs
    self.bulkDays = bulkDays
  }
}

/// The songs added in each month of a year (RFC 0008, Step 7).
public struct AddedMonths: Sendable, Hashable {
  public var year: Int
  /// Always 12 months, with 0 for a month that no song was added in.
  public var months: [MonthAdditions]
  /// The month, 1 to 12, that the time that was asked for is in, which is not over yet.
  public var partialMonth: Int?
  /// The month, 1 to 12, of the first song of the history, when it is in the year.
  public var firstMonth: Int?

  public init(
    year: Int, months: [MonthAdditions], partialMonth: Int? = nil, firstMonth: Int? = nil
  ) {
    self.year = year
    self.months = months
    self.partialMonth = partialMonth
    self.firstMonth = firstMonth
  }

  /// The months that have happened: all of them, or those until the month that is not over.
  public var pastMonths: [MonthAdditions] {
    months.filter { $0.month <= (partialMonth ?? 12) }
  }

  public var songs: Int { months.reduce(0) { $0 + $1.songs } }
}

extension ListeningHistory {
  /// The songs added in each month of a year, the albums and artists whose first song was, and the
  /// songs of the days added in bulk (`bulkDays()`). A month is in the time zone of the policy. Each
  /// row of a history of `ListeningMeasure.additions` is a song.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`, when it is in the
  ///   year.
  public func addedMonths(of year: Int, now: Date = .now) -> AddedMonths {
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

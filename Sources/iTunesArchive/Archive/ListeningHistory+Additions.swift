//
//  ListeningHistory+Additions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// A day that songs were added in bulk on (RFC 0008, Step 7), such as the day a collection was
/// imported.
struct BulkDay: Sendable, Hashable {
  /// The start of the day, in the time zone of the history.
  var day: Date
  var songs: Int
}

extension ListeningHistory {
  /// The fewest songs that a day added in bulk has.
  package static let bulkSongs = 100
  /// The share of the songs already added that a day added in bulk has at least.
  package static let bulkShare = 0.02

  /// The songs that are no longer in the library. They are counted, since this is what was added,
  /// unless `inLibrary()` leaves them out.
  package var songsGone: Int { songs.reduce(0) { $0 + ($1.gone ? 1 : 0) } }

  /// The history without the rows of the songs that are no longer in the library, so that it is of
  /// only what is still there. The songs keep their places in `songs`, so `songsGone` still says
  /// how many were left out. Each row of a history of `ListeningMeasure.additions` is a song.
  package func inLibrary() -> ListeningHistory {
    var builder = Builder(
      policy: policy, measure: measure, songs: songs, albums: albums, artists: artists,
      snapshotDates: snapshotDates)
    for row in dates.indices where !songs[songIndices[row]].gone {
      builder.append(
        date: dates[row], song: songIndices[row], plays: plays[row],
        snapshot: snapshotIndices[row], carried: carried[row])
    }
    return builder.finish()
  }

  /// The days that songs were added in bulk on, oldest first. A day is added in bulk when it has at
  /// least `bulkSongs`, and at least `bulkShare` of the songs added before it. The first catches
  /// the first day, when there are none before it, and the second leaves out a day of an ordinary
  /// big purchase once the library is large. A day is in the time zone of the policy. Each row of a
  /// history of `ListeningMeasure.additions` is a song.
  func bulkDays() -> [BulkDay] {
    let calendar = calendar
    var days = [BulkDay]()
    var row = 0
    while row < dates.count {
      let day = calendar.startOfDay(for: dates[row])
      let next = calendar.date(byAdding: .day, value: 1, to: day) ?? .distantFuture
      let end = firstRow(notBefore: next, from: row)
      let songs = end - row
      if songs >= Self.bulkSongs, Double(songs) >= Self.bulkShare * Double(row) {
        days.append(BulkDay(day: day, songs: songs))
      }
      row = end
    }
    return days
  }

  /// The songs added in each year, from the year of the first to the year of the last, oldest
  /// first. A year with none is 0. A year is in the time zone of the policy, and has the songs of
  /// its days added in bulk (`bulkDays()`). Each row of a history of `ListeningMeasure.additions`
  /// is a song.
  package func yearsAdded() -> [YearAdditions] {
    guard let first = dates.first, let last = dates.last else { return [] }
    let calendar = calendar
    let bulk = Dictionary(grouping: bulkDays()) { calendar.component(.year, from: $0.day) }
    let firstYear = calendar.component(.year, from: first)
    let lastYear = calendar.component(.year, from: last)
    var seenAlbums = Set<Int>()
    var seenArtists = Set<Int>()
    var row = 0
    return (firstYear...lastYear).map { year in
      let end = firstRow(notBefore: startOfYear(year + 1, in: calendar), from: row)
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
      let days = bulk[year] ?? []
      return YearAdditions(
        year: year, songs: end - row, albums: albums, newArtists: newArtists, duration: duration,
        bulkSongs: days.reduce(0) { $0 + $1.songs }, bulkDays: days.count)
    }
  }

  /// The days of a year with the songs added on each, the albums whose first song was, and whether
  /// it is a day added in bulk (`bulkDays()`). A day is in the time zone of the policy. Each row of
  /// a history of `ListeningMeasure.additions` is a song.
  /// - Parameter now: The time that is not over yet. Its day is `partialDay`.
  package func addedCalendar(of year: Int, now: Date = .now) -> AddedCalendar {
    let calendar = calendar
    // Each row is one song with one play, so the plays of a day are its songs.
    let byDay = yearCalendar(of: year, now: now)
    let bulk = Set(bulkDays().map(\.day))
    var row = firstRow(notBefore: startOfYear(year, in: calendar))
    // An album is new on a day when none of its songs was added before.
    var seenAlbums = Set((0..<row).map { songs[songIndices[$0]].album })
    let days = byDay.days.map { day in
      let end = row + day.plays
      var albums = 0
      for index in row..<end where seenAlbums.insert(songs[songIndices[index]].album).inserted {
        albums += 1
      }
      row = end
      return AddedDay(
        date: day.date, songs: day.plays, albums: albums,
        bulk: bulk.contains(calendar.startOfDay(for: day.date)))
    }
    return AddedCalendar(year: year, days: days, partialDay: byDay.partialDay)
  }

  /// The songs added from January 1 until `now`, and from January 1 of the year before until the
  /// same time of it (February 28 for February 29), in the time zone of the policy. It is nil when
  /// nothing was added before `now`.
  package func addedSoFar(now: Date = .now) -> AdditionsSoFar? {
    guard let first = dates.first, first <= now else { return nil }
    let calendar = calendar
    let year = calendar.component(.year, from: now)
    let thisYear = startOfYear(year, in: calendar)
    let lastYear = startOfYear(year - 1, in: calendar)
    let then = calendar.date(byAdding: .year, value: -1, to: now) ?? lastYear
    return AdditionsSoFar(
      year: year, songs: firstRow(notBefore: now) - firstRow(notBefore: thisYear),
      lastYearSongs: firstRow(notBefore: then) - firstRow(notBefore: lastYear))
  }
}

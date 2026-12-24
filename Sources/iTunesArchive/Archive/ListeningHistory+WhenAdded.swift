//
//  ListeningHistory+WhenAdded.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

extension ListeningHistory {
  /// The dated plays of each year, from the year of the first to the year of the last, by when
  /// their songs were added. A year is in the time zone of this history, for the play and for the
  /// date added. A play without a time is in no year, so it is not counted.
  /// - Parameter additions: The history of the songs added (`ListeningMeasure.additions`), whose
  ///   songs have the same IDs: each is a song that no successor replaced, at the earliest date of
  ///   it and of the songs it replaced. It has all of the time, so a song added before the start
  ///   of this history is counted as earlier.
  package func playsByWhenAdded(_ additions: ListeningHistory) -> [YearPlaysByAdded] {
    guard let first = dates.first, let last = dates.last else { return [] }
    let calendar = calendar
    var yearAdded = [String: Int]()
    for row in 0..<additions.count {
      let id = additions.songs[additions.songIndices[row]].id
      let year = calendar.component(.year, from: additions.dates[row])
      yearAdded[id] = min(yearAdded[id] ?? year, year)
    }
    let songYears = songs.map { yearAdded[$0.id] }
    var row = 0
    return (calendar.component(.year, from: first)...calendar.component(.year, from: last)).map {
      year in
      let end = firstRow(notBefore: startOfYear(year + 1, in: calendar), from: row)
      var counts = YearPlaysByAdded(
        year: year, addedThatYear: 0, addedYearBefore: 0, addedEarlier: 0)
      for index in row..<end {
        guard let added = songYears[songIndices[index]] else {
          counts.noDateAdded += 1
          continue
        }
        switch year - added {
        case ...0: counts.addedThatYear += 1
        case 1: counts.addedYearBefore += 1
        default: counts.addedEarlier += 1
        }
      }
      row = end
      return counts
    }
  }

  /// The dated plays of each month, from the month of the first to the month of the last, by
  /// whether their songs were first added within the year before each play. A month is in the time
  /// zone of this history. A play without a time is in no month, so it is not counted.
  /// - Parameter additions: The history of the songs added, as for `playsByWhenAdded(_:)`.
  package func monthlyPlaysByWhenAdded(_ additions: ListeningHistory) -> [MonthPlaysByAdded] {
    guard let first = dates.first, let last = dates.last else { return [] }
    let calendar = calendar
    var firstAdded = [String: Date]()
    for row in 0..<additions.count {
      let id = additions.songs[additions.songIndices[row]].id
      firstAdded[id] = min(firstAdded[id] ?? additions.dates[row], additions.dates[row])
    }
    let songAdded = songs.map { firstAdded[$0.id] }
    var months = [MonthPlaysByAdded]()
    var year = calendar.component(.year, from: first)
    var month = calendar.component(.month, from: first)
    let lastStart = startOfMonth(
      calendar.component(.year, from: last), calendar.component(.month, from: last), in: calendar)
    var row = 0
    while true {
      let start = startOfMonth(year, month, in: calendar)
      if start > lastStart { break }
      (year, month) = month == 12 ? (year + 1, 1) : (year, month + 1)
      let end = firstRow(notBefore: startOfMonth(year, month, in: calendar), from: row)
      var counts = MonthPlaysByAdded(month: start, addedWithinYear: 0, addedLongerAgo: 0)
      for index in row..<end {
        guard let added = songAdded[songIndices[index]] else {
          counts.noDateAdded += 1
          continue
        }
        let yearBefore =
          calendar.date(byAdding: .year, value: -1, to: dates[index]) ?? dates[index]
        if added >= yearBefore {
          counts.addedWithinYear += 1
        } else {
          counts.addedLongerAgo += 1
        }
      }
      row = end
      months.append(counts)
    }
    return months
  }
}

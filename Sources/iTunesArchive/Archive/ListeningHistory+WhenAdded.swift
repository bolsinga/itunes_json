//
//  ListeningHistory+WhenAdded.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// The dated plays of a year by when their songs were added (RFC 0008, Step 7, "New music or old
/// favorites").
public struct YearPlaysByAdded: Sendable, Hashable, Identifiable {
  public var year: Int
  /// The plays of songs added in the year. A song whose date added is after the play, which a date
  /// that Music reset can make, is counted here too.
  public var addedThatYear: Int
  /// The plays of songs added in the year before.
  public var addedYearBefore: Int
  /// The plays of songs added before the year before.
  public var addedEarlier: Int
  /// The plays of songs that have no date added, which are in none of the others.
  public var noDateAdded: Int

  public var id: Int { year }

  public init(
    year: Int, addedThatYear: Int, addedYearBefore: Int, addedEarlier: Int, noDateAdded: Int = 0
  ) {
    self.year = year
    self.addedThatYear = addedThatYear
    self.addedYearBefore = addedYearBefore
    self.addedEarlier = addedEarlier
    self.noDateAdded = noDateAdded
  }

  /// The plays of songs that have a date added, which the shares are of.
  public var counted: Int { addedThatYear + addedYearBefore + addedEarlier }

  /// The share of `counted` that is of songs added that year, the year before and earlier, or nil
  /// when none is counted.
  public var shares: (thatYear: Double, yearBefore: Double, earlier: Double)? {
    guard counted > 0 else { return nil }
    let total = Double(counted)
    return (
      Double(addedThatYear) / total, Double(addedYearBefore) / total, Double(addedEarlier) / total
    )
  }
}

extension ListeningHistory {
  /// The dated plays of each year, from the year of the first to the year of the last, by when
  /// their songs were added. A year is in the time zone of this history, for the play and for the
  /// date added. A play without a time is in no year, so it is not counted.
  /// - Parameter additions: The history of the songs added (`ListeningMeasure.additions`), whose
  ///   songs have the same IDs: each is a song that no successor replaced, at the earliest date of
  ///   it and of the songs it replaced. It has all of the time, so a song added before the start
  ///   of this history is counted as earlier.
  public func playsByWhenAdded(_ additions: ListeningHistory) -> [YearPlaysByAdded] {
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
}

//
//  ListeningHistory+Estimate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// The plays of a year: the ones that have a time, and an estimate of the ones that do not (RFC
/// 0008, Step 2).
public struct YearEstimate: Sendable, Hashable, Identifiable, Codable {
  public var year: Int
  /// The plays that have a time and are in the year.
  public var datedPlays: Int
  /// The plays that have no time, spread over the time that they were played in, as far as it falls
  /// in the year. It is a model, and not a count.
  public var estimatedPlays: Double
  /// The milliseconds of the dated plays, as the current duration of each song.
  public var datedPlayTime: Int
  /// The milliseconds of the estimated plays.
  public var estimatedPlayTime: Double

  public var id: Int { year }

  public var totalPlays: Double { Double(datedPlays) + estimatedPlays }
  public var totalPlayTime: Double { Double(datedPlayTime) + estimatedPlayTime }

  public init(
    year: Int, datedPlays: Int, estimatedPlays: Double, datedPlayTime: Int,
    estimatedPlayTime: Double
  ) {
    self.year = year
    self.datedPlays = datedPlays
    self.estimatedPlays = estimatedPlays
    self.datedPlayTime = datedPlayTime
    self.estimatedPlayTime = estimatedPlayTime
  }
}

extension ListeningHistory {
  /// The time that a row's undated plays were played in: from the later of the middle of the day of
  /// the snapshot before the row's and the date its song was added, to the time of its dated play.
  /// A snapshot is a day, so it was made at some time in that day, and the middle is where the
  /// error is least. The first snapshot has none before it, and its plays start at the date added.
  /// nil when the row has no undated plays, is carried from another song, has no start, or has a
  /// start that is not before its dated play (a play before the date added, or a count that was
  /// reset). The plays of such a row are put at its dated play.
  public func undatedSpan(at row: Int) -> Range<Date>? {
    spans(in: calendar)[row]
  }

  /// The span of every row, which is worked out from the days of the snapshots once.
  func spans(in calendar: Calendar) -> [Range<Date>?] {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = .gmt
    // The middle of the day of each snapshot, in the zone of the policy, and nil for one with no
    // date. The day of a snapshot is the date of the machine that made it, so it is that day here.
    let middles: [Date?] = snapshotDates.map { day in
      day.flatMap { day -> Date? in
        let start = calendar.date(from: utc.dateComponents([.year, .month, .day], from: day))
        guard let start, let end = calendar.date(byAdding: .day, value: 1, to: start) else {
          return nil
        }
        return start.addingTimeInterval(end.timeIntervalSince(start) / 2)
      }
    }
    // The nearest snapshot before each one that has a date.
    var before = [Date?](repeating: nil, count: middles.count)
    var latest: Date?
    for (index, middle) in middles.enumerated() {
      before[index] = latest
      if let middle { latest = middle }
    }
    return (0..<count).map { row in
      guard plays[row] > 1, !carried[row] else { return nil }
      let previous = before[snapshotIndices[row]]
      let added = songs[songIndices[row]].added
      let start: Date?
      switch (previous, added) {
      case (let previous?, let added?): start = max(previous, added)
      case (let previous?, nil): start = previous
      case (nil, let added?): start = added
      case (nil, nil): start = nil
      }
      guard let start, start < dates[row] else { return nil }
      return start..<dates[row]
    }
  }

  /// The plays of every year from the earliest year that an undated play starts in, or the first
  /// year with a dated play, to the last year with one, in the time zone of the policy. An
  /// undated play is spread evenly over the time of its row's span, so a row's plays add up to
  /// what it has, and the plays of a year are the dated ones and the parts of the others that
  /// fall in it.
  public func estimatedYears() -> [YearEstimate] {
    guard let firstDate = dates.first, let lastDate = dates.last else { return [] }
    let calendar = calendar
    let spans = spans(in: calendar)
    let lastYear = calendar.component(.year, from: lastDate)
    var firstYear = calendar.component(.year, from: firstDate)
    for case let span? in spans {
      firstYear = min(firstYear, calendar.component(.year, from: span.lowerBound))
    }
    // The start of each year, and of the year after the last.
    let starts = (firstYear...(lastYear + 1)).map { startOfYear($0, in: calendar) }
    let count = starts.count - 1
    var datedPlays = [Int](repeating: 0, count: count)
    var datedTime = [Int](repeating: 0, count: count)
    var estimatedPlays = [Double](repeating: 0, count: count)
    var estimatedTime = [Double](repeating: 0, count: count)

    /// The index of the year that a time is in.
    func year(of date: Date) -> Int {
      var low = 0
      var high = count
      while low < high {
        let middle = (low + high) / 2
        if starts[middle + 1] <= date { low = middle + 1 } else { high = middle }
      }
      return min(low, count - 1)
    }

    for row in 0..<self.count {
      let duration = Double(songs[songIndices[row]].duration)
      let datedYear = year(of: dates[row])
      datedPlays[datedYear] += 1
      datedTime[datedYear] += songs[songIndices[row]].duration
      let others = Double(plays[row] - 1)
      guard others > 0 else { continue }
      guard let span = spans[row] else {
        estimatedPlays[datedYear] += others
        estimatedTime[datedYear] += others * duration
        continue
      }
      let length = span.upperBound.timeIntervalSince(span.lowerBound)
      var index = year(of: span.lowerBound)
      while index < count, starts[index] < span.upperBound {
        let overlap =
          min(starts[index + 1], span.upperBound).timeIntervalSince(
            max(starts[index], span.lowerBound))
        if overlap > 0 {
          let share = others * overlap / length
          estimatedPlays[index] += share
          estimatedTime[index] += share * duration
        }
        index += 1
      }
    }
    return (0..<count).map {
      YearEstimate(
        year: firstYear + $0, datedPlays: datedPlays[$0], estimatedPlays: estimatedPlays[$0],
        datedPlayTime: datedTime[$0], estimatedPlayTime: estimatedTime[$0])
    }
  }
}

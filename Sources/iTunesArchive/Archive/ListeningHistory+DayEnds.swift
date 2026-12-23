//
//  ListeningHistory+DayEnds.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

extension ListeningHistory {
  /// The fewest days an artist or album is first or last to be listed.
  package static let dayEndMinimumDays = 3

  /// The artists or albums that start and end a day, over the days whose plays have times
  /// (`sessionSplit(now:)`). A session is of the day it starts on, midnight to midnight in the
  /// time zone of the policy. A day's first is the first song of its first session, and its last
  /// the last song of its last. A first song with plays that have no time is not known to be
  /// first, since those plays may have been earlier, so that day has no first. Chance gives each
  /// artist or album played on a day the same chance to be its first, and its last: one over how
  /// many were played that day. An item is listed when it is first, or last, on at least
  /// `dayEndMinimumDays` days and more often than chance.
  package func dayEnds(by subject: RankingSubject, now: Date = .now) -> DayEnds {
    guard let split = sessionSplit(now: now) else {
      return DayEnds(subject: subject, window: nil)
    }
    var ends = DayEnds(
      subject: subject, window: split.window, days: split.days, split: split.fit != nil,
      undatedShare: split.undatedShare)
    guard split.fit != nil else { return ends }
    let calendar = calendar

    /// The sessions of one day: its first and last rows, and what was played.
    struct Day {
      var start: Date
      var first: Int
      var last: Int
      var played: Set<Int>
    }
    var days = [Day]()
    for session in split.sessions {
      let start = calendar.startOfDay(for: dates[session.lowerBound])
      let played = Set(session.map { key(of: songIndices[$0], by: subject) })
      if let index = days.indices.last, days[index].start == start {
        days[index].last = session.upperBound
        days[index].played.formUnion(played)
      } else {
        days.append(
          Day(start: start, first: session.lowerBound, last: session.upperBound, played: played))
      }
    }
    ends.daysPlayed = days.count

    var daysPlayed = [Int: Int]()
    var firsts = [Int: Int]()
    var lasts = [Int: Int]()
    var expectedFirsts = [Int: Double]()
    var expectedLasts = [Int: Double]()
    var firstStarts = [TimeInterval]()
    var lastEnds = [TimeInterval]()
    var previous: (start: Date, last: Int)?
    for day in days {
      let share = 1 / Double(day.played.count)
      let sure = plays[day.first] == 1
      for item in day.played {
        daysPlayed[item, default: 0] += 1
        expectedLasts[item, default: 0] += share
        if sure { expectedFirsts[item, default: 0] += share }
      }
      let first = key(of: songIndices[day.first], by: subject)
      let last = key(of: songIndices[day.last], by: subject)
      lasts[last, default: 0] += 1
      lastEnds.append(
        dates[day.last].timeIntervalSince(day.start)
          + Double(songs[songIndices[day.last]].duration) / 1000)
      if sure {
        firsts[first, default: 0] += 1
        firstStarts.append(dates[day.first].timeIntervalSince(day.start))
        if let previous, calendar.date(byAdding: .day, value: 1, to: previous.start) == day.start,
          previous.last == first
        {
          ends.pickedUp += 1
        }
      } else {
        ends.unsureFirsts += 1
      }
      previous = (day.start, last)
    }
    ends.firstStart = AlbumReturn.median(firstStarts)
    ends.lastEnd = AlbumReturn.median(lastEnds)

    let listed = Set(firsts.filter { $0.value >= Self.dayEndMinimumDays }.keys)
      .union(lasts.filter { $0.value >= Self.dayEndMinimumDays }.keys)
    ends.items = listed.sorted().map { index in
      let item = item(at: index, plays: 0, by: subject)
      return DayEndItem(
        id: index, title: item.title, artist: item.artist, daysPlayed: daysPlayed[index] ?? 0,
        firsts: firsts[index] ?? 0, lasts: lasts[index] ?? 0,
        expectedFirsts: expectedFirsts[index] ?? 0, expectedLasts: expectedLasts[index] ?? 0)
    }
    return ends
  }

}

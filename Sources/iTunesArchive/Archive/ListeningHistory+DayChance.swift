//
//  ListeningHistory+DayChance.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// How likely a day is to have a play of an artist or album (RFC 0008, Step 4).
public struct ItemDayChance: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The days of the window that have a dated play of the item.
  public var days: Int
  /// The chance, 0 to 1, that a day has a play of the item: the middle of the range.
  public var chance: Double
  /// The range of the chance, which holds it with the probability of `DayChances.level`. It is
  /// widened by how much the weeks vary.
  public var range: ClosedRange<Double>
  /// How many times more the days with a play vary from week to week than independent days do, at
  /// least 1.
  public var dispersion: Double

  public init(
    id: Int, title: String, artist: String? = nil, days: Int, chance: Double,
    range: ClosedRange<Double>, dispersion: Double = 1
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.days = days
    self.chance = chance
    self.range = range
    self.dispersion = dispersion
  }
}

/// The chance of a day with each of the artists or albums played on the most days.
public struct DayChances: Sendable, Hashable {
  public var subject: RankingSubject
  /// The days that are counted, or nil when no day has plays with times. They start after the last
  /// gap between snapshots of more than `ListeningHistory.daySnapshotGap` days, and end at the end
  /// of the day of the last snapshot, or at the start of today when that is earlier.
  public var window: DateInterval?
  /// The days of the window.
  public var days: Int
  /// The share, 0 to 1, of the plays of the window that have no time. They are in no day, so they
  /// are not counted.
  public var undatedShare: Double
  /// The probability that a range holds its chance.
  public var level: Double
  /// The items played on the most days, the most first. It is empty when the window has fewer
  /// than `ListeningHistory.dayChanceMinimumDays` days.
  public var items: [ItemDayChance]

  public init(
    subject: RankingSubject, window: DateInterval?, days: Int, undatedShare: Double = 0,
    level: Double, items: [ItemDayChance]
  ) {
    self.subject = subject
    self.window = window
    self.days = days
    self.undatedShare = undatedShare
    self.level = level
    self.items = items
  }
}

extension ListeningHistory {
  /// The probability that the range of a chance holds it.
  public static let dayChanceLevel = 0.95
  /// The most days apart that snapshots can be for the plays between them to have their days. A
  /// play that a snapshot did not catch before the song was played again has no time, and in a
  /// longer gap too many of them are missing from their days (RFC 0008, "Resolution").
  public static let daySnapshotGap = 7
  /// The fewest days that a chance is worked out from: four weeks, so that the weeks can vary.
  public static let dayChanceMinimumDays = 28

  /// The days whose plays have times, in the time zone of the policy: from the end of the day of
  /// the last snapshot that ends a gap of more than `daySnapshotGap` days (or of the first
  /// snapshot, whose plays have no time back to the dates added) and no earlier than the start of
  /// the policy, to the end of the day of the last snapshot, or to the start of the day of `now`
  /// when that is earlier.
  func daysWithTimes(in calendar: Calendar, now: Date) -> DateInterval? {
    let ends = snapshotDates.compactMap { $0 }.compactMap { endOfSnapshotDay($0, in: calendar) }
    guard var start = ends.first, let last = ends.last else { return nil }
    let gap = Double(Self.daySnapshotGap) * 86_400
    for (earlier, later) in zip(ends, ends.dropFirst()) where later.timeIntervalSince(earlier) > gap
    {
      start = later
    }
    if policy.since != .distantPast {
      start = max(start, calendar.startOfDay(for: policy.since))
    }
    let end = min(last, calendar.startOfDay(for: now))
    return start < end ? DateInterval(start: start, end: end) : nil
  }

  /// The chance that a day has a dated play of each of the `limit` artists or albums played on the
  /// most days, over the days whose plays have times (`daysWithTimes(in:now:)`), or the last
  /// `days` of them. A day is midnight to midnight in the time zone of the policy. Ties of days go
  /// to the title, then to the index, so the order is always the same.
  public func dayChances(
    by subject: RankingSubject, days: Int? = nil, limit: Int, now: Date = .now
  ) -> DayChances {
    let calendar = calendar
    guard var window = daysWithTimes(in: calendar, now: now) else {
      return DayChances(
        subject: subject, window: nil, days: 0, level: Self.dayChanceLevel, items: [])
    }
    if let days, let start = calendar.date(byAdding: .day, value: -days, to: window.end),
      start > window.start
    {
      window = DateInterval(start: start, end: window.end)
    }
    // A day with a change to daylight saving is 23 or 25 hours, so the days are rounded.
    func day(of date: Date) -> Int {
      Int((calendar.startOfDay(for: date).timeIntervalSince(window.start) / 86_400).rounded())
    }
    let dayCount = day(of: window.end)

    var played = [Int: Set<Int>]()
    var dated = 0
    var undated = 0
    for row in firstRow(notBefore: window.start)..<firstRow(notBefore: window.end) {
      played[key(of: songIndices[row], by: subject), default: []].insert(day(of: dates[row]))
      dated += 1
      undated += plays[row] - 1
    }
    let undatedShare = dated + undated > 0 ? Double(undated) / Double(dated + undated) : 0

    var items = [ItemDayChance]()
    if dayCount >= Self.dayChanceMinimumDays {
      // Weeks from the start of the window. The last can be shorter.
      let weekCount = (dayCount + 6) / 7
      let titles = played.keys.map { ($0, item(at: $0, plays: 0, by: subject)) }
      let top = titles.sorted {
        let (lhs, rhs) = (played[$0.0]?.count ?? 0, played[$1.0]?.count ?? 0)
        if lhs != rhs { return lhs > rhs }
        if $0.1.title != $1.1.title { return $0.1.title < $1.1.title }
        return $0.0 < $1.0
      }
      .prefix(max(limit, 0))
      for (index, item) in top {
        let days = played[index] ?? []
        var weeks = (0..<weekCount).map { week in
          (days: min(7, dayCount - week * 7), played: 0)
        }
        for day in days { weeks[day / 7].played += 1 }
        let estimate = DayChance.estimate(weeks: weeks, level: Self.dayChanceLevel)
        items.append(
          ItemDayChance(
            id: index, title: item.title, artist: item.artist, days: days.count,
            chance: estimate.chance, range: estimate.lower...estimate.upper,
            dispersion: estimate.dispersion))
      }
    }
    return DayChances(
      subject: subject, window: window, days: dayCount, undatedShare: undatedShare,
      level: Self.dayChanceLevel, items: items)
  }
}

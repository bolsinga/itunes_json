//
//  ListeningHistory+DayChance.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

extension ListeningHistory {
  /// The probability that the range of a chance holds it.
  static let dayChanceLevel = 0.95
  /// The most days apart that snapshots can be for the plays between them to have their days
  /// whatever they hold. A play that a snapshot did not catch before the song was played again has
  /// no time, and in a longer gap more of them can be missing from their days (RFC 0008,
  /// "Resolution").
  package static let daySnapshotGap = 7
  /// The largest share, 0 to 1, of the plays of a longer gap between snapshots that can have no
  /// time for the plays of the gap to have their days. A gap when little was played, or each song
  /// only once, hides few plays, however long it is.
  package static let daySnapshotGapUndatedShare = 0.25
  /// The fewest days that a chance is worked out from: four weeks, so that the weeks can vary.
  package static let dayChanceMinimumDays = 28

  /// The days whose plays have times, in the time zone of the policy: from the end of the day of
  /// the last snapshot that ends a gap of more than `daySnapshotGap` days in which more than
  /// `daySnapshotGapUndatedShare` of the plays have no time (or of the first snapshot, whose plays
  /// have no time back to the dates added) and no earlier than the start of the policy, to the end
  /// of the day of the last snapshot, or to the start of the day of `now` when that is earlier.
  func daysWithTimes(in calendar: Calendar, now: Date) -> DateInterval? {
    let ends = snapshotDates.indices.compactMap { index in
      snapshotDates[index].flatMap { endOfSnapshotDay($0, in: calendar) }.map {
        (index: index, end: $0)
      }
    }
    guard var start = ends.first?.end, let last = ends.last?.end else { return nil }
    // The plays that each snapshot found, with a time and without one. Carried plays are of the
    // whole history of a song, and not of a gap, so they are left out.
    var dated = Array(repeating: 0, count: snapshotDates.count)
    var undated = dated
    for row in plays.indices where !carried[row] && dated.indices.contains(snapshotIndices[row]) {
      dated[snapshotIndices[row]] += 1
      undated[snapshotIndices[row]] += plays[row] - 1
    }
    let gap = Double(Self.daySnapshotGap) * 86_400
    for (earlier, later) in zip(ends, ends.dropFirst())
    where later.end.timeIntervalSince(earlier.end) > gap {
      // A snapshot with no date between the two is a part of the gap.
      let found = (earlier.index + 1)...later.index
      let withTime = found.reduce(0) { $0 + dated[$1] }
      let withoutTime = found.reduce(0) { $0 + undated[$1] }
      let all = withTime + withoutTime
      if all > 0 && Double(withoutTime) / Double(all) > Self.daySnapshotGapUndatedShare {
        start = later.end
      }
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
  package func dayChances(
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

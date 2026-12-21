//
//  ListeningHistory+Changes.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// How an artist or album was played lately against before, as shares of all the plays of each
/// window (RFC 0008, Step 3).
public struct ItemChange: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The plays of the item before and lately. The plays that have no time are spread over the time
  /// they were played in (Step 2), so these can be fractions of a play.
  public var before: Double
  public var lately: Double
  /// How many times its share of the plays lately is its share before: the middle of the range.
  public var ratio: Double
  /// The range of the ratio, which holds it with the probability of `RisingAndFalling.level`.
  public var range: ClosedRange<Double>

  public init(
    id: Int, title: String, artist: String?, before: Double, lately: Double, ratio: Double,
    range: ClosedRange<Double>
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.before = before
    self.lately = lately
    self.ratio = ratio
    self.range = range
  }
}

/// What the plays lately are compared with (RFC 0008, Step 3).
public enum ChangeBaseline: String, Sendable, Hashable, CaseIterable {
  /// The same number of days just before.
  case daysBefore
  /// The same days a year earlier.
  case yearEarlier
}

/// The artists or albums that are played clearly more, or clearly less, lately than before.
public struct RisingAndFalling: Sendable, Hashable {
  public var subject: RankingSubject
  /// What the plays lately are compared with.
  public var baseline: ChangeBaseline
  /// The days of the baseline, and the same number of days lately. Lately ends at the start of
  /// today, or at the end of the day of the last snapshot when that is earlier, since plays after
  /// it are not known yet. The baseline is the days just before, or the same days a year earlier.
  public var before: DateInterval
  public var lately: DateInterval
  /// Whether the window before starts before the history does, so that its plays are too few and
  /// everything would look like it rose. Nothing is rising or falling then.
  public var isTruncated: Bool
  /// Whether the snapshots around the days a year earlier are too far apart for the plays that
  /// have no time to be spread well into them. Nothing is rising or falling then.
  public var isSparse: Bool
  /// How many times more the plays vary than if each were independent of the others, as an
  /// album played through does: the Pearson χ² of the dated plays of each item on each day, over
  /// its degrees of freedom, and at least 1. The plays are divided by it before they are compared.
  public var dispersion: Double
  /// The plays of the library in each window.
  public var beforePlays: Double
  public var latelyPlays: Double
  /// The share, 0 to 1, of the plays of both windows that have no time and were spread into them.
  public var estimatedShare: Double
  /// What a typical item plays like, fitted from the window before. nil when a window has no plays,
  /// and then nothing is rising or falling.
  public var prior: GammaPrior?
  /// The probability that a range holds its ratio.
  public var level: Double
  /// The items whose whole range is above 1, the clearest first: by the low end of the range.
  public var rising: [ItemChange]
  /// The items whose whole range is below 1, the clearest first: by the high end of the range.
  public var falling: [ItemChange]
  /// The items whose ratio is above or below 1, but whose range has 1 in it, so there are too few
  /// plays to be sure.
  public var unsureRising: Int
  public var unsureFalling: Int

  public init(
    subject: RankingSubject, baseline: ChangeBaseline = .daysBefore, before: DateInterval,
    lately: DateInterval, isTruncated: Bool = false, isSparse: Bool = false,
    dispersion: Double = 1, beforePlays: Double,
    latelyPlays: Double, estimatedShare: Double, prior: GammaPrior?, level: Double,
    rising: [ItemChange], falling: [ItemChange], unsureRising: Int, unsureFalling: Int
  ) {
    self.subject = subject
    self.baseline = baseline
    self.before = before
    self.lately = lately
    self.isTruncated = isTruncated
    self.isSparse = isSparse
    self.dispersion = dispersion
    self.beforePlays = beforePlays
    self.latelyPlays = latelyPlays
    self.estimatedShare = estimatedShare
    self.prior = prior
    self.level = level
    self.rising = rising
    self.falling = falling
    self.unsureRising = unsureRising
    self.unsureFalling = unsureFalling
  }
}

extension ListeningHistory {
  /// The probability that the range of a change holds its ratio. A 90% range lists several percent
  /// of the items that did not change, which is tens of artists in a large library (RFC 0008,
  /// Step 3).
  public static let changeLevel = 0.99

  /// The most days apart that the snapshots around the days a year earlier can be. Past it, the
  /// plays that have no time are spread too thinly to compare (RFC 0008, Step 3).
  public static let yearEarlierSnapshotGap = 35

  /// The artists or albums whose share of the plays is clearly higher, or clearly lower, in the
  /// last `days` days than in the `days` days before. Both windows end at the start of the day of
  /// `ending`, in the time zone of the policy, so that day is the first one after them. They end at
  /// the start of the day of `now` when that is earlier, so neither has a day that is not over, and
  /// at the end of the day of the last snapshot when that is earlier still. With no `ending`, they
  /// end at `now`. Any day can be the end, such as January 1 for the windows through the end of a
  /// year.
  ///
  /// The baseline is the `days` days before, or the same days a year earlier. A year earlier needs `days` to be less than a year, and the
  /// snapshots around it no more than `yearEarlierSnapshotGap` days apart.
  ///
  /// The plays of an item are its dated plays in a window, and its plays that have no time spread
  /// over the time they were played in (Step 2) as far as that falls in the window. Its rate is its
  /// share of the plays of the library in the window, so playing more music overall does not make
  /// everything rise. A prior, fitted from the window before over the items with a play in either
  /// window, pulls an item with few plays toward typical, so 2 plays to 4 is not a change and 200
  /// to 400 is. An item is rising when even the low end of its range is above 1, and falling when
  /// even the high end is below 1.
  ///
  /// Plays come in runs, such as an album played through, so they vary far more than independent
  /// plays would, and a range for independent plays is much too narrow. The plays are divided by
  /// their dispersion before they are compared, which widens every range by its square root.
  public func risingAndFalling(
    by subject: RankingSubject, days: Int, against baseline: ChangeBaseline = .daysBefore,
    ending: Date? = nil, now: Date = .now
  ) -> RisingAndFalling {
    let calendar = calendar
    let end = min(
      calendar.startOfDay(for: ending ?? now), calendar.startOfDay(for: now),
      endOfLastSnapshot(in: calendar) ?? .distantFuture)
    let middle = calendar.date(byAdding: .day, value: -days, to: end) ?? end
    // The baseline is the window before. A year earlier, the time between it and lately is a
    // bucket of its own whose plays are left out.
    let baselineEnd =
      baseline == .yearEarlier ? (calendar.date(byAdding: .year, value: -1, to: end) ?? end) : end
    let start =
      baseline == .yearEarlier
      ? (calendar.date(byAdding: .day, value: -days, to: baselineEnd) ?? baselineEnd)
      : (calendar.date(byAdding: .day, value: -days, to: middle) ?? middle)
    let beforeEnd = baseline == .yearEarlier ? min(baselineEnd, middle) : middle
    let buckets = EstimateBuckets(
      starts: beforeEnd < middle ? [start, beforeEnd, middle, end] : [start, middle, end])
    let latelyBucket = buckets.count - 1

    var before = [Double](repeating: 0, count: itemCount(of: subject))
    var lately = before
    var estimated = 0.0
    // The dated plays of each item on each day of the windows, for the dispersion.
    var daily = [ItemDay: Double]()
    var dayTotals = [Int: Double]()
    let spans = spans(in: calendar)
    // A span ends at its dated play, so a row before the start has nothing in the windows.
    for row in firstRow(notBefore: start)..<count {
      let item = key(of: songIndices[row], by: subject)
      /// Adds plays to a bucket that is a window, and returns whether it is one.
      @discardableResult func add(_ bucket: Int, _ plays: Double) -> Bool {
        if bucket == 0 {
          before[item] += plays
        } else if bucket == latelyBucket {
          lately[item] += plays
        } else {
          return false
        }
        return true
      }
      let inside = dates[row] < end && (dates[row] < beforeEnd || dates[row] >= middle)
      if inside {
        add(buckets.index(of: dates[row]), 1)
        // A day with a change to daylight saving is 23 or 25 hours, so the days are rounded.
        let day = Int(
          (calendar.startOfDay(for: dates[row]).timeIntervalSince(start) / 86_400).rounded())
        daily[ItemDay(item: item, day: day), default: 0] += 1
        dayTotals[day, default: 0] += 1
      }
      let others = Double(plays[row] - 1)
      guard others > 0 else { continue }
      if let span = spans[row] {
        buckets.spread(others, over: span) { bucket, share in
          if add(bucket, share) { estimated += share }
        }
      } else if inside {
        add(buckets.index(of: dates[row]), others)
        estimated += others
      }
    }

    let beforePlays = before.reduce(0, +)
    let latelyPlays = lately.reduce(0, +)
    let items = before.indices.filter { before[$0] > 0 || lately[$0] > 0 }
    let historyStart = policy.since == .distantPast ? dates.first : policy.since
    let isTruncated = historyStart.map { start < $0 } ?? true
    let isSparse =
      baseline == .yearEarlier
      && (beforeEnd > middle
        || hasSparseSnapshots(around: DateInterval(start: start, end: beforeEnd)))
    let dispersion = Self.dispersion(daily, dayTotals: dayTotals)
    let prior =
      latelyPlays > 0 && !isTruncated && !isSparse
      ? GammaPoisson.fit(
        counts: items.map { before[$0] / dispersion }, plays: beforePlays / dispersion)
      : nil

    var rising = [ItemChange]()
    var falling = [ItemChange]()
    var unsureRising = 0
    var unsureFalling = 0
    if let prior {
      for index in items {
        let ratio = GammaPoisson.ratio(
          lately: lately[index] / dispersion, of: latelyPlays / dispersion,
          before: before[index] / dispersion, of: beforePlays / dispersion, prior: prior,
          level: Self.changeLevel)
        if ratio.lower > 1 || ratio.upper < 1 {
          let item = item(at: index, plays: 0, by: subject)
          let change = ItemChange(
            id: index, title: item.title, artist: item.artist, before: before[index],
            lately: lately[index], ratio: ratio.estimate, range: ratio.lower...ratio.upper)
          if ratio.lower > 1 { rising.append(change) } else { falling.append(change) }
        } else if ratio.estimate >= 1 {
          unsureRising += 1
        } else {
          unsureFalling += 1
        }
      }
    }
    /// Equal ends are ordered by the title, then the index, so the order is always the same.
    func isBefore(_ lhs: ItemChange, _ rhs: ItemChange, _ lhsEnd: Double, _ rhsEnd: Double)
      -> Bool
    {
      if lhsEnd != rhsEnd { return lhsEnd < rhsEnd }
      if lhs.title != rhs.title { return lhs.title < rhs.title }
      return lhs.id < rhs.id
    }
    rising.sort { isBefore($0, $1, -$0.range.lowerBound, -$1.range.lowerBound) }
    falling.sort { isBefore($0, $1, $0.range.upperBound, $1.range.upperBound) }

    let total = beforePlays + latelyPlays
    return RisingAndFalling(
      subject: subject, baseline: baseline, before: DateInterval(start: start, end: beforeEnd),
      lately: DateInterval(start: middle, end: end), isTruncated: isTruncated, isSparse: isSparse,
      dispersion: dispersion, beforePlays: beforePlays,
      latelyPlays: latelyPlays, estimatedShare: total > 0 ? estimated / total : 0, prior: prior,
      level: Self.changeLevel, rising: rising, falling: falling, unsureRising: unsureRising,
      unsureFalling: unsureFalling)
  }

  /// The end of the day of the last snapshot that has a date, in the time zone of the policy. The
  /// day of a snapshot is the date of the machine that made it, so it is that day here, as in
  /// `spans(in:)`.
  func endOfLastSnapshot(in calendar: Calendar) -> Date? {
    guard let day = snapshotDates.last(where: { $0 != nil }) ?? nil else { return nil }
    return endOfSnapshotDay(day, in: calendar)
  }

  /// The end of the day of a snapshot, in the time zone of `calendar`. The day of a snapshot is the
  /// date of the machine that made it, so it is that day here, as in `spans(in:)`.
  func endOfSnapshotDay(_ date: Date, in calendar: Calendar) -> Date? {
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = .gmt
    return calendar.date(from: utc.dateComponents([.year, .month, .day], from: date)).flatMap {
      calendar.date(byAdding: .day, value: 1, to: $0)
    }
  }

  /// Whether the snapshots that a window falls between are more than `yearEarlierSnapshotGap` days
  /// apart, or the window starts before the first snapshot, whose plays have no time back to the
  /// dates added. The snapshots with no date are not counted.
  func hasSparseSnapshots(around window: DateInterval) -> Bool {
    let days = snapshotDates.compactMap { $0 }
    guard let first = days.first else { return false }
    if window.start < first { return true }
    let gap = Double(Self.yearEarlierSnapshotGap) * 86_400
    for (earlier, later) in zip(days, days.dropFirst())
    where earlier < window.end && later > window.start && later.timeIntervalSince(earlier) > gap {
      return true
    }
    return false
  }

  /// An item on a day of the windows.
  private struct ItemDay: Hashable {
    let item: Int
    let day: Int
  }

  /// The Pearson χ² of the plays of each item on each day over its degrees of freedom, at least 1.
  /// The expected plays of an item on a day are its plays times the share of all the plays that
  /// the day has, and the cells with no plays add up to what they are expected to have, so the
  /// sum is over the cells with plays: Σ o²/e − n.
  private static func dispersion(_ daily: [ItemDay: Double], dayTotals: [Int: Double]) -> Double {
    var itemTotals = [Int: Double]()
    for (cell, plays) in daily { itemTotals[cell.item, default: 0] += plays }
    let total = dayTotals.values.reduce(0, +)
    let freedom = Double((itemTotals.count - 1) * (dayTotals.count - 1))
    guard freedom > 0 else { return 1 }
    var sum = 0.0
    for (cell, plays) in daily {
      let expected = (itemTotals[cell.item] ?? 0) * (dayTotals[cell.day] ?? 0) / total
      sum += plays * plays / expected
    }
    return max(1, (sum - total) / freedom)
  }
}

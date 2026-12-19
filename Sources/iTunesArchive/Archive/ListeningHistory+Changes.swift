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

/// The artists or albums that are played clearly more, or clearly less, lately than before.
public struct RisingAndFalling: Sendable, Hashable {
  public var subject: RankingSubject
  /// The days before, and the same number of days lately, which end at the start of today.
  public var before: DateInterval
  public var lately: DateInterval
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
    subject: RankingSubject, before: DateInterval, lately: DateInterval, beforePlays: Double,
    latelyPlays: Double, estimatedShare: Double, prior: GammaPrior?, level: Double,
    rising: [ItemChange], falling: [ItemChange], unsureRising: Int, unsureFalling: Int
  ) {
    self.subject = subject
    self.before = before
    self.lately = lately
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

  /// The artists or albums whose share of the plays is clearly higher, or clearly lower, in the
  /// last `days` days than in the `days` days before. Both windows end at the start of the day of
  /// `now`, in the time zone of the policy, so neither has a day that is not over.
  ///
  /// The plays of an item are its dated plays in a window, and its plays that have no time spread
  /// over the time they were played in (Step 2) as far as that falls in the window. Its rate is its
  /// share of the plays of the library in the window, so playing more music overall does not make
  /// everything rise. A prior, fitted from the window before over the items with a play in either
  /// window, pulls an item with few plays toward typical, so 2 plays to 4 is not a change and 200
  /// to 400 is. An item is rising when even the low end of its range is above 1, and falling when
  /// even the high end is below 1.
  public func risingAndFalling(by subject: RankingSubject, days: Int, now: Date = .now)
    -> RisingAndFalling
  {
    let calendar = calendar
    let end = calendar.startOfDay(for: now)
    let middle = calendar.date(byAdding: .day, value: -days, to: end) ?? end
    let start = calendar.date(byAdding: .day, value: -days, to: middle) ?? middle
    let buckets = EstimateBuckets(starts: [start, middle, end])

    var before = [Double](repeating: 0, count: itemCount(of: subject))
    var lately = before
    var estimated = 0.0
    let spans = spans(in: calendar)
    // A span ends at its dated play, so a row before the start has nothing in the windows.
    for row in firstRow(notBefore: start)..<count {
      let item = key(of: songIndices[row], by: subject)
      func add(_ window: Int, _ plays: Double) {
        if window == 0 { before[item] += plays } else { lately[item] += plays }
      }
      let inside = dates[row] < end
      if inside { add(buckets.index(of: dates[row]), 1) }
      let others = Double(plays[row] - 1)
      guard others > 0 else { continue }
      if let span = spans[row] {
        buckets.spread(others, over: span) { window, share in
          add(window, share)
          estimated += share
        }
      } else if inside {
        add(buckets.index(of: dates[row]), others)
        estimated += others
      }
    }

    let beforePlays = before.reduce(0, +)
    let latelyPlays = lately.reduce(0, +)
    let items = before.indices.filter { before[$0] > 0 || lately[$0] > 0 }
    let prior =
      latelyPlays > 0
      ? GammaPoisson.fit(counts: items.map { before[$0] }, plays: beforePlays) : nil

    var rising = [ItemChange]()
    var falling = [ItemChange]()
    var unsureRising = 0
    var unsureFalling = 0
    if let prior {
      for index in items {
        let ratio = GammaPoisson.ratio(
          lately: lately[index], of: latelyPlays, before: before[index], of: beforePlays,
          prior: prior, level: Self.changeLevel)
        if ratio.lower > 1 || ratio.upper < 1 {
          let item = item(at: index, plays: 0, by: subject)
          let change = ItemChange(
            id: index, title: item.title, artist: item.artist, before: before[index],
            lately: lately[index], ratio: ratio.estimate, range: ratio.lower...ratio.upper)
          if ratio.lower > 1 { rising.append(change) } else { falling.append(change) }
        } else if ratio.estimate > 1 {
          unsureRising += 1
        } else if ratio.estimate < 1 {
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
      subject: subject, before: DateInterval(start: start, end: middle),
      lately: DateInterval(start: middle, end: end), beforePlays: beforePlays,
      latelyPlays: latelyPlays, estimatedShare: total > 0 ? estimated / total : 0, prior: prior,
      level: Self.changeLevel, rising: rising, falling: falling, unsureRising: unsureRising,
      unsureFalling: unsureFalling)
  }
}

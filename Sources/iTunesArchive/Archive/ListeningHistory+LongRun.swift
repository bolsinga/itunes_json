//
//  ListeningHistory+LongRun.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// How long each point of a long run is (RFC 0008, Step 3).
public enum LongRunPeriod: String, Sendable, Hashable, CaseIterable {
  /// January 1 to January 1.
  case year
  /// January 1 to July 1, and July 1 to January 1.
  case halfYear

  /// The months of a period.
  public var months: Int { self == .year ? 12 : 6 }
}

/// How an artist or album was played over the years: the trend of its share of all the plays of
/// each period.
public struct ItemTrend: Sendable, Hashable, Identifiable {
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The periods that the item is judged over, the first and the last.
  public var first: DateInterval
  public var last: DateInterval
  /// How many periods it is judged over.
  public var periods: Int
  /// Its plays in those periods. The plays that have no time are spread over the time they were
  /// played in (Step 2), so this can have fractions of a play.
  public var plays: Double
  /// How many times as much of all the plays it has each year: the middle of the range.
  public var perYear: Double
  /// The range of `perYear`, which holds it with the probability of `LongRun.level`.
  public var range: ClosedRange<Double>

  public init(
    id: Int, title: String, artist: String?, first: DateInterval, last: DateInterval, periods: Int,
    plays: Double, perYear: Double, range: ClosedRange<Double>
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.first = first
    self.last = last
    self.periods = periods
    self.plays = plays
    self.perYear = perYear
    self.range = range
  }
}

/// The artists or albums that have been played clearly more, or clearly less, over the years.
public struct LongRun: Sendable, Hashable {
  public var subject: RankingSubject
  public var period: LongRunPeriod
  /// The complete periods of the history, oldest first.
  public var periods: [DateInterval]
  /// The months after the first song of an item was added before its periods start.
  public var waitMonths: Int
  /// The fewest periods that an item is judged over.
  public var atLeast: Int
  /// The probability that a range holds its trend.
  public var level: Double
  /// The share, 0 to 1, of the plays of the periods that have no time and were spread into them.
  public var estimatedShare: Double
  /// The items whose whole range is above 1, the clearest first: by the low end of the range.
  public var growing: [ItemTrend]
  /// The items whose whole range is below 1, the clearest first: by the high end of the range.
  public var fading: [ItemTrend]
  /// The items that are judged, whose trend is up or down but whose range has 1 in it.
  public var unsureGrowing: Int
  public var unsureFading: Int
  /// The items with plays that have fewer than `atLeast` periods, so are not judged.
  public var tooFewPeriods: Int

  /// Whether the history has fewer complete periods than `atLeast`, so nothing can be judged.
  public var isTooShort: Bool { periods.count < atLeast }

  public init(
    subject: RankingSubject, period: LongRunPeriod, periods: [DateInterval], waitMonths: Int,
    atLeast: Int, level: Double, estimatedShare: Double, growing: [ItemTrend],
    fading: [ItemTrend], unsureGrowing: Int, unsureFading: Int, tooFewPeriods: Int
  ) {
    self.subject = subject
    self.period = period
    self.periods = periods
    self.waitMonths = waitMonths
    self.atLeast = atLeast
    self.level = level
    self.estimatedShare = estimatedShare
    self.growing = growing
    self.fading = fading
    self.unsureGrowing = unsureGrowing
    self.unsureFading = unsureFading
    self.tooFewPeriods = tooFewPeriods
  }
}

extension ListeningHistory {
  /// The artists or albums whose share of the plays has grown, or faded, clearly over the complete
  /// periods of the history, from its start to the start of the day of `ending` (or `now`, and no
  /// later than the end of the day of the last snapshot).
  ///
  /// The trend of an item is the steady change in its share of all the plays of each period that
  /// fits its plays best (`PoissonTrend`), with a range at `changeLevel` as wide as its plays vary
  /// around that line, shown as a factor each year. A period with no plays of the item is a 0, so
  /// an item that stops being played fades. Plays vary around a line by more than chance, as taste
  /// does, and an item's variation from a few periods is often too small by chance, so none is
  /// taken as less than the tenth percentile of all the items'.
  ///
  /// An item is followed from the first period that starts `waitMonths` or more after its first
  /// song was added, so that an album bought lately does not grow from nothing, and is judged when
  /// it has `atLeast` periods and a play in one of them. A period with no plays in the library is
  /// left out.
  public func longRun(
    by subject: RankingSubject, period: LongRunPeriod = .year, waitMonths: Int = 12,
    atLeast: Int = 7, ending: Date? = nil, now: Date = .now
  ) -> LongRun {
    let calendar = calendar
    let end = min(
      calendar.startOfDay(for: ending ?? now), calendar.startOfDay(for: now),
      endOfLastSnapshot(in: calendar) ?? .distantFuture)
    let periods = longRunPeriods(period, through: end, in: calendar)
    let level = Self.changeLevel
    func result(
      estimated: Double = 0, growing: [ItemTrend] = [], fading: [ItemTrend] = [],
      unsure: (Int, Int) = (0, 0), tooFew: Int = 0
    ) -> LongRun {
      LongRun(
        subject: subject, period: period, periods: periods, waitMonths: waitMonths,
        atLeast: atLeast, level: level, estimatedShare: estimated, growing: growing,
        fading: fading, unsureGrowing: unsure.0, unsureFading: unsure.1, tooFewPeriods: tooFew)
    }
    guard let first = periods.first, let last = periods.last, periods.count >= atLeast else {
      return result()
    }

    let itemCount = itemCount(of: subject)
    let buckets = EstimateBuckets(starts: periods.map(\.start) + [last.end])
    var plays = Array(repeating: [Double](repeating: 0, count: itemCount), count: periods.count)
    var estimated = 0.0
    let spans = spans(in: calendar)
    for row in firstRow(notBefore: first.start)..<count {
      let item = key(of: songIndices[row], by: subject)
      let inside = dates[row] < last.end
      if inside { plays[buckets.index(of: dates[row])][item] += 1 }
      let others = Double(self.plays[row] - 1)
      guard others > 0 else { continue }
      if let span = spans[row] {
        buckets.spread(others, over: span) { bucket, share in
          plays[bucket][item] += share
          estimated += share
        }
      } else if inside {
        plays[buckets.index(of: dates[row])][item] += others
        estimated += others
      }
    }
    let library = plays.map { $0.reduce(0, +) }
    let total = library.reduce(0, +)

    // The first period of each item, from the date its first song was added.
    var added = [Date?](repeating: nil, count: itemCount)
    for song in songs.indices {
      guard let date = songs[song].added else { continue }
      let item = key(of: song, by: subject)
      if added[item].map({ date < $0 }) ?? true { added[item] = date }
    }

    // The fit of each item that is judged.
    var fits = [(item: Int, judged: [Int], plays: Double, fit: PoissonTrend.Fit?)]()
    var tooFew = 0
    for item in 0..<itemCount {
      let start = added[item].flatMap {
        calendar.date(byAdding: .month, value: waitMonths, to: $0)
      }
      let from =
        start.map { start in periods.firstIndex { $0.start >= start } ?? periods.count } ?? 0
      // A period with no plays in the library is left out.
      let judged = (from..<periods.count).filter { library[$0] > 0 }
      let itemPlays = judged.reduce(0) { $0 + plays[$1][item] }
      guard itemPlays > 0 else { continue }
      guard judged.count >= atLeast else {
        tooFew += 1
        continue
      }
      let fit = PoissonTrend.fit(
        plays: judged.map { plays[$0][item] }, offsets: judged.map { log(library[$0]) })
      fits.append((item, judged, itemPlays, fit))
    }
    // The dispersion of an item comes from a few periods, so it is often too small by chance.
    // None is less than the tenth percentile of the dispersions of all of them.
    let dispersions = fits.compactMap { $0.fit?.dispersion }.sorted()
    let floor = max(
      1, dispersions.isEmpty ? 1 : dispersions[(dispersions.count - 1) / 10])
    let periodsPerYear = 12 / Double(period.months)

    var growing = [ItemTrend]()
    var fading = [ItemTrend]()
    var unsure = (0, 0)
    for (item, judged, itemPlays, fit) in fits {
      guard let fit, let firstJudged = judged.first, let lastJudged = judged.last else {
        // Plays with no line that fits best are not sure either way.
        unsure.0 += 1
        continue
      }
      let slopes = PoissonTrend.range(
        of: fit, dispersion: max(floor, fit.dispersion), level: level)
      let perYear = exp(fit.slope * periodsPerYear)
      let range = exp(slopes.lowerBound * periodsPerYear)...exp(slopes.upperBound * periodsPerYear)
      if range.lowerBound > 1 || range.upperBound < 1 {
        let shown = self.item(at: item, plays: 0, by: subject)
        let trend = ItemTrend(
          id: item, title: shown.title, artist: shown.artist, first: periods[firstJudged],
          last: periods[lastJudged], periods: judged.count, plays: itemPlays, perYear: perYear,
          range: range)
        if range.lowerBound > 1 { growing.append(trend) } else { fading.append(trend) }
      } else if fit.slope >= 0 {
        unsure.0 += 1
      } else {
        unsure.1 += 1
      }
    }
    func isBefore(_ lhs: ItemTrend, _ rhs: ItemTrend, _ lhsEnd: Double, _ rhsEnd: Double) -> Bool {
      if lhsEnd != rhsEnd { return lhsEnd < rhsEnd }
      if lhs.title != rhs.title { return lhs.title < rhs.title }
      return lhs.id < rhs.id
    }
    growing.sort { isBefore($0, $1, -$0.range.lowerBound, -$1.range.lowerBound) }
    fading.sort { isBefore($0, $1, $0.range.upperBound, $1.range.upperBound) }
    return result(
      estimated: total > 0 ? estimated / total : 0, growing: growing, fading: fading,
      unsure: unsure, tooFew: tooFew)
  }

  /// The complete periods from the start of the history to `end`: those that start on or after
  /// the start of the policy (or the first play, for all of the history) and end on or before
  /// `end`.
  func longRunPeriods(_ period: LongRunPeriod, through end: Date, in calendar: Calendar)
    -> [DateInterval]
  {
    guard let historyStart = policy.since == .distantPast ? dates.first : policy.since else {
      return []
    }
    let year = calendar.component(.year, from: historyStart)
    var start = startOfYear(year, in: calendar)
    var periods = [DateInterval]()
    while let next = calendar.date(byAdding: .month, value: period.months, to: start), next <= end {
      if start >= historyStart { periods.append(DateInterval(start: start, end: next)) }
      start = next
    }
    return periods
  }
}

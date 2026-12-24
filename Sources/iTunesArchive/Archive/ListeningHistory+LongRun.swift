//
//  ListeningHistory+LongRun.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

extension ListeningHistory {
  /// The artists or albums whose share of the plays has grown, or faded, clearly over the complete
  /// periods of the history, from its start to the start of the day of `ending` (or `now`, and no
  /// later than the end of the day of the last snapshot). The periods are laid by `alignment`.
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
  /// it has `atLeast` periods and a play in one of them, and is played in `LongRun.playedShare` of
  /// them or more. A period with no plays in the library is left out.
  package func longRun(
    by subject: RankingSubject, period: LongRunPeriod = .year,
    alignment: LongRunAlignment = .latest, waitMonths: Int = 12, atLeast: Int = 7,
    ending: Date? = nil, now: Date = .now
  ) -> LongRun {
    let calendar = calendar
    let end = min(
      calendar.startOfDay(for: ending ?? now), calendar.startOfDay(for: now),
      endOfLastSnapshot(in: calendar) ?? .distantFuture)
    let periods = longRunPeriods(period, alignment: alignment, through: end, in: calendar)
    let level = Self.changeLevel
    func result(
      estimated: Double = 0, growing: [ItemTrend] = [], fading: [ItemTrend] = [],
      unsure: (Int, Int) = (0, 0), tooFew: Int = 0, tooSparse: Int = 0
    ) -> LongRun {
      LongRun(
        subject: subject, period: period, alignment: alignment, periods: periods,
        waitMonths: waitMonths,
        atLeast: atLeast, level: level, estimatedShare: estimated, growing: growing,
        fading: fading, unsureGrowing: unsure.0, unsureFading: unsure.1, tooFewPeriods: tooFew,
        tooSparse: tooSparse)
    }
    guard let first = periods.first, let last = periods.last, periods.count >= atLeast else {
      return result()
    }

    let itemCount = itemCount(of: subject)
    let buckets = EstimateBuckets(
      starts: periods.map(\.start) + [last.end], halfLife: undatedHalfLife)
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
    var tooSparse = 0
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
      let played = judged.count { plays[$0][item] >= LongRun.playedPlays }
      guard Double(played) >= LongRun.playedShare * Double(judged.count) else {
        tooSparse += 1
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
        var shares = [Double?](repeating: nil, count: periods.count)
        var fitted = [Double?](repeating: nil, count: periods.count)
        let middle = Double(judged.count - 1) / 2
        for (index, period) in judged.enumerated() {
          shares[period] = plays[period][item] / library[period]
          fitted[period] = exp(fit.intercept + fit.slope * (Double(index) - middle))
        }
        let trend = ItemTrend(
          id: item, title: shown.title, artist: shown.artist, first: periods[firstJudged],
          last: periods[lastJudged], periods: judged.count, plays: itemPlays, perYear: perYear,
          range: range, shares: shares, fitted: fitted)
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
      unsure: unsure, tooFew: tooFew, tooSparse: tooSparse)
  }

  /// The complete periods from the start of the history to `end`: those that start on or after
  /// the start of the policy (or the first play, for all of the history) and end on or before
  /// `end`.
  func longRunPeriods(
    _ period: LongRunPeriod, alignment: LongRunAlignment = .month(1), through end: Date,
    in calendar: Calendar
  ) -> [DateInterval] {
    guard let historyStart = policy.since == .distantPast ? dates.first : policy.since,
      historyStart < end
    else {
      return []
    }
    // Each edge is worked out from one date, and not from the edge before it, so that a day that
    // a short month cuts (August 31 to February 28) does not move the edges after it.
    let origin: Date
    let first: Int
    if let month = alignment.startMonth {
      // The first edge is in the year before the history, so no period is missed.
      let year = calendar.component(.year, from: historyStart) - 1
      guard
        let start = calendar.date(
          byAdding: .month, value: month - 1, to: startOfYear(year, in: calendar))
      else { return [] }
      origin = start
      first = 0
    } else {
      // The last edge is `end`. The first is as far back as a whole number of periods goes.
      var count = 0
      while let edge = calendar.date(
        byAdding: .month, value: -(count + 1) * period.months, to: end),
        edge >= historyStart
      {
        count += 1
      }
      origin = end
      first = -count
    }
    var periods = [DateInterval]()
    var index = first
    while let start = calendar.date(byAdding: .month, value: index * period.months, to: origin),
      let next = calendar.date(byAdding: .month, value: (index + 1) * period.months, to: origin),
      next <= end
    {
      if start >= historyStart { periods.append(DateInterval(start: start, end: next)) }
      index += 1
    }
    return periods
  }
}

//
//  ListeningHistory+Estimate.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Foundation

/// The time that a row's plays that have no time were played in.
struct UndatedSpan: Sendable, Equatable {
  let range: Range<Date>
  /// Whether it starts at the date its song was added, after the snapshot before, so the song was
  /// new in it. A span of the first snapshot also starts at the date added, but that is the start
  /// of the library, whose songs are often music that was had before and was added all at once,
  /// so it is not new.
  let fromAdded: Bool

  var lowerBound: Date { range.lowerBound }
  var upperBound: Date { range.upperBound }
}

/// Consecutive periods of time, such as the years or the months of a history, that a time or the
/// span of an undated play is placed in.
struct EstimateBuckets {
  /// The start of each bucket, and the end of the last.
  let starts: [Date]
  /// The half-life of the weights of a span that starts at the date its song was added, or nil for
  /// an even spread.
  let halfLife: TimeInterval?

  init(starts: [Date], halfLife: TimeInterval?) {
    self.starts = starts
    self.halfLife = halfLife
  }

  var count: Int { starts.count - 1 }

  /// The index of the bucket that a time is in. A time before the first is in the first, and one
  /// after the last is in the last.
  func index(of date: Date) -> Int {
    var low = 0
    var high = count
    while low < high {
      let middle = (low + high) / 2
      if starts[middle + 1] <= date { low = middle + 1 } else { high = middle }
    }
    return min(low, count - 1)
  }

  /// Calls `body` with each bucket that a span overlaps, and the part of `plays` that falls in it.
  /// A span that starts at the date its song was added has its plays weighted by `halfLife` from
  /// that date, so more of them are soon after it, since a new song is played most then. Any other
  /// span, of a song that was already in the library, has them spread evenly, as does every span
  /// when `halfLife` is nil.
  func spread(
    _ plays: Double, over span: UndatedSpan, _ body: (_ bucket: Int, _ share: Double) -> Void
  ) {
    let length = span.upperBound.timeIntervalSince(span.lowerBound)
    // The weight of a part of the span, from `offset` seconds after its start for `width` seconds,
    // as a share of the weight of the whole span.
    let share: (_ offset: Double, _ width: Double) -> Double
    if let halfLife, span.fromAdded {
      let rate = log(2) / halfLife
      let whole = -expm1(-rate * length)
      share = { offset, width in exp(-rate * offset) * -expm1(-rate * width) / whole }
    } else {
      share = { _, width in width / length }
    }
    var bucket = index(of: span.lowerBound)
    while bucket < count, starts[bucket] < span.upperBound {
      let start = max(starts[bucket], span.lowerBound)
      let overlap = min(starts[bucket + 1], span.upperBound).timeIntervalSince(start)
      if overlap > 0 {
        body(bucket, plays * share(start.timeIntervalSince(span.lowerBound), overlap))
      }
      bucket += 1
    }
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
  func undatedSpan(at row: Int) -> Range<Date>? {
    spans(in: calendar)[row]?.range
  }

  /// The span of every row, which is worked out from the days of the snapshots once.
  func spans(in calendar: Calendar) -> [UndatedSpan?] {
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
      let fromAdded: Bool
      switch (previous, added) {
      case (let previous?, let added?):
        start = max(previous, added)
        fromAdded = added >= previous
      case (let previous?, nil):
        start = previous
        fromAdded = false
      case (nil, let added?):
        start = added
        fromAdded = false
      case (nil, nil):
        start = nil
        fromAdded = false
      }
      guard let start, start < dates[row] else { return nil }
      return UndatedSpan(range: start..<dates[row], fromAdded: fromAdded)
    }
  }

  /// The plays of every year from the earliest year that an undated play starts in, or the first
  /// year with a dated play, to the last year with one, in the time zone of the policy. An
  /// undated play is spread over the time of its row's span (`EstimateBuckets.spread`), so a row's plays add up to
  /// what it has, and the plays of a year are the dated ones and the parts of the others that
  /// fall in it.
  package func estimatedYears() -> [YearEstimate] {
    guard let firstDate = dates.first, let lastDate = dates.last else { return [] }
    let calendar = calendar
    let spans = spans(in: calendar)
    let lastYear = calendar.component(.year, from: lastDate)
    var firstYear = calendar.component(.year, from: firstDate)
    for case let span? in spans {
      firstYear = min(firstYear, calendar.component(.year, from: span.lowerBound))
    }
    // The start of each year, and of the year after the last.
    let buckets = EstimateBuckets(
      starts: (firstYear...(lastYear + 1)).map { startOfYear($0, in: calendar) },
      halfLife: undatedHalfLife)
    let count = buckets.count
    var datedPlays = [Int](repeating: 0, count: count)
    var datedTime = [Int](repeating: 0, count: count)
    var estimatedPlays = [Double](repeating: 0, count: count)
    var estimatedTime = [Double](repeating: 0, count: count)

    for row in 0..<self.count {
      let duration = Double(songs[songIndices[row]].duration)
      let datedYear = buckets.index(of: dates[row])
      datedPlays[datedYear] += 1
      datedTime[datedYear] += songs[songIndices[row]].duration
      let others = Double(plays[row] - 1)
      guard others > 0 else { continue }
      guard let span = spans[row] else {
        estimatedPlays[datedYear] += others
        estimatedTime[datedYear] += others * duration
        continue
      }
      buckets.spread(others, over: span) { index, share in
        estimatedPlays[index] += share
        estimatedTime[index] += share * duration
      }
    }
    return (0..<count).map {
      YearEstimate(
        year: firstYear + $0, datedPlays: datedPlays[$0], estimatedPlays: estimatedPlays[$0],
        datedPlayTime: datedTime[$0], estimatedPlayTime: estimatedTime[$0])
    }
  }
}

extension ListeningHistory {
  /// The months of every year that has a play, dated or estimated, oldest first, in the time zone of
  /// the policy. The plays that have no time are spread over the months of their span as the
  /// years are in `estimatedYears()`, so the months of a year add up to what the year has, and a
  /// row that has no span puts its plays in the month of its dated play. The months have the
  /// plays that have no time and so `undated` is 0.
  /// - Parameter now: The time that is not over yet. Its month is `partialMonth`.
  package func estimatedMonthsByYear(now: Date = .now) -> [YearMonths] {
    guard let firstDate = dates.first, let lastDate = dates.last else { return [] }
    let calendar = calendar
    let spans = spans(in: calendar)
    let lastYear = calendar.component(.year, from: lastDate)
    var firstYear = calendar.component(.year, from: firstDate)
    for case let span? in spans {
      firstYear = min(firstYear, calendar.component(.year, from: span.lowerBound))
    }
    let yearCount = lastYear - firstYear + 1
    // The start of each month of every year, and of the month after the last.
    let buckets = EstimateBuckets(
      starts: (0..<(12 * yearCount)).map {
        startOfMonth(firstYear + $0 / 12, $0 % 12 + 1, in: calendar)
      } + [startOfYear(lastYear + 1, in: calendar)], halfLife: undatedHalfLife)
    var dated = [Int](repeating: 0, count: buckets.count)
    var estimated = [Double](repeating: 0, count: buckets.count)
    for row in 0..<count {
      let month = buckets.index(of: dates[row])
      dated[month] += 1
      let others = Double(plays[row] - 1)
      guard others > 0 else { continue }
      guard let span = spans[row] else {
        estimated[month] += others
        continue
      }
      buckets.spread(others, over: span) { estimated[$0] += $1 }
    }
    return (0..<yearCount).compactMap { offset in
      let range = (12 * offset)..<(12 * offset + 12)
      guard range.contains(where: { dated[$0] > 0 || estimated[$0] > 0 }) else { return nil }
      let months = range.map {
        MonthPlays(
          month: $0 - range.lowerBound + 1, start: buckets.starts[$0], plays: dated[$0],
          estimatedPlays: estimated[$0])
      }
      let partial = range.first { buckets.starts[$0] <= now && now < buckets.starts[$0 + 1] }
        .map { $0 - range.lowerBound + 1 }
      return YearMonths(
        year: firstYear + offset, months: months, undated: 0, partialMonth: partial,
        isEstimated: true)
    }
  }
}

extension ListeningHistory {
  /// The span of each row whose plays that have no time can be put in days: its snapshot is no
  /// more than `yearEarlierSnapshotGap` days after the one before, so the plays are spread over a
  /// month or so. A row with such a gap and no span of its own (a play before the date added, or
  /// a count that was reset) has its plays at its dated play, as in `estimatedYears()`, so its
  /// span is the second before it. nil for the other rows, whose plays stay in no day: an even
  /// spread over a longer gap would put a thin layer of plays on every day of it, and a carried row
  /// has the plays of the whole history of another song.
  func daySpans(in calendar: Calendar) -> [UndatedSpan?] {
    let spans = spans(in: calendar)
    return spans.indices.map { row in
      guard plays[row] > 1, !carried[row], let gap = gapDays(at: row),
        gap <= Self.yearEarlierSnapshotGap
      else { return nil }
      return spans[row]
        ?? UndatedSpan(range: dates[row].addingTimeInterval(-1)..<dates[row], fromAdded: false)
    }
  }

  /// The plays that have no time spread over consecutive days, with the spans of `daySpans(in:)`,
  /// and the plays that have no time of the rows dated in the days that are in no day.
  func estimatedDays(in buckets: EstimateBuckets, spans: [UndatedSpan?]) -> (
    estimated: [Double], unplaced: Int
  ) {
    var estimated = [Double](repeating: 0, count: max(buckets.count, 0))
    guard let first = buckets.starts.first, let last = buckets.starts.last else {
      return (estimated, 0)
    }
    var unplaced = 0
    // A span ends at its row's dated play and is no longer than the gap, and a day or two, so the
    // rows that reach into the days are dated no later than that after them.
    let reach = Double(Self.yearEarlierSnapshotGap + 2) * 86_400
    for row in firstRow(notBefore: first)..<firstRow(notBefore: last.addingTimeInterval(reach))
    where plays[row] > 1 {
      guard let span = spans[row] else {
        if dates[row] < last { unplaced += plays[row] - 1 }
        continue
      }
      buckets.spread(Double(plays[row] - 1), over: span) { estimated[$0] += $1 }
    }
    return (estimated, unplaced)
  }
}

//
//  ListeningHistory+DayLikelihood.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// Something about a day that can make a play of an artist or album more or less likely.
public enum DayFactor: Sendable, Hashable {
  /// A weekday, 1 for Sunday to 7 for Saturday, as `Calendar` numbers them.
  case weekday(Int)
  /// A month, 1 to 12.
  case month(Int)
  /// The day before had a play.
  case afterPlay
  /// None of the `ListeningHistory.dayLookBack` days before had a play.
  case afterQuiet
}

/// How much more or less likely than a usual day a day with a factor is to have a play.
public struct FactorLikelihood: Sendable, Hashable, Identifiable {
  public var factor: DayFactor
  public var id: DayFactor { factor }
  /// The days counted that have the factor.
  public var days: Int
  /// Those of them that have a play.
  public var played: Int
  /// The chance of a day with the factor over the chance of a usual day, the rest of the day
  /// being as it was.
  public var ratio: Double
  /// The range of the ratio, which holds it with the probability of `DayLikelihood.level`.
  public var range: ClosedRange<Double>

  public init(
    factor: DayFactor, days: Int, played: Int, ratio: Double, range: ClosedRange<Double>
  ) {
    self.factor = factor
    self.days = days
    self.played = played
    self.ratio = ratio
    self.range = range
  }

  /// Whether the range leaves out 1, so the factor is more or less likely than usual.
  public var differs: Bool { range.lowerBound > 1 || range.upperBound < 1 }
}

/// The days of a weekday in a month, and those of them with a play, for the grid of the chance by
/// month and weekday.
public struct DayGridCell: Sendable, Hashable {
  /// 1 for Sunday to 7 for Saturday, as `Calendar` numbers them.
  public var weekday: Int
  /// 1 to 12.
  public var month: Int
  /// The days counted that are this weekday in this month.
  public var days: Int
  /// Those of them with a play.
  public var played: Int

  public init(weekday: Int, month: Int, days: Int, played: Int) {
    self.weekday = weekday
    self.month = month
    self.days = days
    self.played = played
  }

  /// The share of the days with a play, 0 to 1, or 0 with no days.
  public var share: Double { days > 0 ? Double(played) / Double(days) : 0 }
}

/// How much the weekday, the month and the plays of the weeks before change the chance that a day
/// has a play of an artist or album (RFC 0008, Step 4).
public struct DayLikelihood: Sendable, Hashable {
  public var subject: RankingSubject
  /// The index of the artist or album in its table of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// The days that are counted, or nil when no day has plays with times. They are the days of
  /// `ListeningHistory.dayChances(by:days:limit:now:)`, less the first `dayLookBack` days, which
  /// are only the weeks before the first of them.
  public var window: DateInterval?
  /// The days of the window.
  public var days: Int
  /// The days of the window with a play.
  public var played: Int
  /// The probability that a range holds its ratio.
  public var level: Double
  /// The weekdays, Sunday first. Empty when there are too few days or no fit.
  public var weekdays: [FactorLikelihood]
  /// The months, January first. Empty when the window is shorter than
  /// `ListeningHistory.dayLikelihoodMonthDays`.
  public var months: [FactorLikelihood]
  /// A play the day before, and none in the weeks before.
  public var lately: [FactorLikelihood]
  /// A cell for each weekday of each month with days counted, by weekday and then month. Empty
  /// when there are too few days, or every day or none has a play.
  public var grid: [DayGridCell]

  public init(
    subject: RankingSubject, id: Int, title: String, artist: String? = nil,
    window: DateInterval?, days: Int, played: Int, level: Double,
    weekdays: [FactorLikelihood] = [], months: [FactorLikelihood] = [],
    lately: [FactorLikelihood] = [], grid: [DayGridCell] = []
  ) {
    self.subject = subject
    self.id = id
    self.title = title
    self.artist = artist
    self.window = window
    self.days = days
    self.played = played
    self.level = level
    self.weekdays = weekdays
    self.months = months
    self.lately = lately
    self.grid = grid
  }

  /// The cell of a weekday and a month, or nil when it has no days.
  public func cell(weekday: Int, month: Int) -> DayGridCell? {
    grid.first { $0.weekday == weekday && $0.month == month }
  }

  /// Whether the factors were worked out.
  public var isFitted: Bool { !weekdays.isEmpty }
}

extension ListeningHistory {
  /// The probability that the range of a ratio holds it. Each item has about 20 ranges, so a
  /// range is wider than the range of a chance, and few are called by chance.
  public static let dayLikelihoodLevel = 0.99
  /// The days before a day whose plays it is given: four weeks.
  public static let dayLookBack = 28
  /// The fewest days that the factors are worked out from: eight weeks.
  public static let dayLikelihoodMinimumDays = 56
  /// The fewest days that the months are worked out from: three years, so that a month is a
  /// season and not one stretch of weeks. With fewer, a month has a few plays, and too many
  /// months are called more likely by chance (RFC 0008, Step 4).
  public static let dayLikelihoodMonthDays = 3 * 365

  /// How much the weekday, the month and the plays of the weeks before change the chance that a
  /// day has a dated play of the artist or album at `index`, over the days whose plays have
  /// times, or the last `days` of them. The first `dayLookBack` days with times are not counted,
  /// so that every day that is has the weeks before it.
  public func dayLikelihood(
    of index: Int, by subject: RankingSubject, days: Int? = nil, now: Date = .now
  ) -> DayLikelihood {
    let calendar = calendar
    let item = item(at: index, plays: 0, by: subject)
    func result(window: DateInterval?, days: Int, played: Int) -> DayLikelihood {
      DayLikelihood(
        subject: subject, id: index, title: item.title, artist: item.artist, window: window,
        days: days, played: played, level: Self.dayLikelihoodLevel)
    }
    guard let full = daysWithTimes(in: calendar, now: now) else {
      return result(window: nil, days: 0, played: 0)
    }
    // A day with a change to daylight saving is 23 or 25 hours, so the days are rounded.
    func day(of date: Date) -> Int {
      Int((calendar.startOfDay(for: date).timeIntervalSince(full.start) / 86_400).rounded())
    }
    let total = day(of: full.end)
    var played = [Bool](repeating: false, count: max(total, 0))
    for row in firstRow(notBefore: full.start)..<firstRow(notBefore: full.end)
    where key(of: songIndices[row], by: subject) == index {
      let day = day(of: dates[row])
      if played.indices.contains(day) { played[day] = true }
    }
    let first = max(Self.dayLookBack, days.map { total - $0 } ?? 0)
    guard first < total,
      let start = calendar.date(byAdding: .day, value: first, to: full.start)
    else {
      return result(window: nil, days: 0, played: 0)
    }
    let window = DateInterval(start: start, end: full.end)
    let counted = played[first...].count(where: { $0 })
    guard total - first >= Self.dayLikelihoodMinimumDays, counted > 0, counted < total - first
    else {
      return result(window: window, days: total - first, played: counted)
    }
    var weekdays = [Int]()
    var months = [Int]()
    for day in 0..<total {
      let date = calendar.date(byAdding: .day, value: day, to: full.start) ?? full.start
      weekdays.append(calendar.component(.weekday, from: date))
      months.append(calendar.component(.month, from: date))
    }
    let factors = DayFactors.fit(
      played: played, first: first, weekdays: weekdays, months: months,
      withMonths: total - first >= Self.dayLikelihoodMonthDays, level: Self.dayLikelihoodLevel)
    var likelihood = result(window: window, days: total - first, played: counted)
    var cells = [Int: DayGridCell]()
    for day in first..<total {
      let key = weekdays[day] * 100 + months[day]
      var cell =
        cells[key] ?? DayGridCell(weekday: weekdays[day], month: months[day], days: 0, played: 0)
      cell.days += 1
      if played[day] { cell.played += 1 }
      cells[key] = cell
    }
    likelihood.grid = cells.keys.sorted().compactMap { cells[$0] }
    if let factors {
      likelihood.weekdays = factors.weekdays
      likelihood.months = factors.months
      likelihood.lately = factors.lately
    }
    return likelihood
  }
}

/// The fit of the factors of the days, from whether each day had a play (RFC 0008, Step 4).
enum DayFactors {
  /// The numbers of a day: 1, a column for each weekday, one for each month (with months), whether
  /// the day before had a play, the share of the 6 days before that with one, and the share of
  /// the 21 days before those.
  private struct Layout {
    let withMonths: Bool
    var weekday: Int { 1 }
    var month: Int { 8 }
    var yesterday: Int { withMonths ? 20 : 8 }
    var week: Int { yesterday + 1 }
    var earlier: Int { yesterday + 2 }
    var count: Int { yesterday + 3 }
  }

  /// The penalty of a weekday or a month: a prior of a normal with a deviation of 1 on its
  /// log-odds, so that a weekday with no play is unlikely and not impossible.
  static let factorPenalty = 1.0
  /// The penalty of the plays before, which are numbers and not kinds of day, and are left
  /// nearly free.
  static let latelyPenalty = 0.01

  /// The factors, from `played`, whether each day had a play, with the weekday and the month of
  /// each day. The days from `first` on are counted, and each is given the `dayLookBack` days
  /// before it. Nil when the fit fails.
  static func fit(
    played: [Bool], first: Int, weekdays: [Int], months: [Int], withMonths: Bool, level: Double
  ) -> (weekdays: [FactorLikelihood], months: [FactorLikelihood], lately: [FactorLikelihood])? {
    let layout = Layout(withMonths: withMonths)
    let lookBack = ListeningHistory.dayLookBack
    func share(_ range: Range<Int>) -> Double {
      let days = range.clamped(to: 0..<played.count)
      guard !days.isEmpty else { return 0 }
      return Double(played[days].count(where: { $0 })) / Double(range.count)
    }
    var rows = [[Double]]()
    var outcomes = [Bool]()
    var clusters = [Int]()
    for day in first..<played.count {
      var x = [Double](repeating: 0, count: layout.count)
      x[0] = 1
      x[layout.weekday + weekdays[day] - 1] = 1
      if withMonths { x[layout.month + months[day] - 1] = 1 }
      x[layout.yesterday] = day > 0 && played[day - 1] ? 1 : 0
      x[layout.week] = share((day - 7)..<(day - 1))
      x[layout.earlier] = share((day - lookBack)..<(day - 7))
      rows.append(x)
      outcomes.append(played[day])
      clusters.append((day - first) / 7)
    }
    var penalties = [Double](repeating: factorPenalty, count: layout.count)
    penalties[0] = 0
    for j in [layout.yesterday, layout.week, layout.earlier] { penalties[j] = latelyPenalty }
    guard
      let model = LogisticRegression.fit(
        rows: rows, outcomes: outcomes, clusters: clusters, penalties: penalties)
    else { return nil }

    let z = GammaPoisson.normalQuantile(1 - (1 - level) / 2)
    let sparseRows = rows.map(sparse)
    /// The mean of each number over the days.
    let means = (0..<layout.count).map { j in
      rows.reduce(0) { $0 + $1[j] } / Double(rows.count)
    }

    /// The factor that `change` gives every day, against the days as they were. Its ratio is of
    /// mean chances, which is not normal; the log odds that `contrast` weighs the coefficients by
    /// is. So the range moves the coefficients by `z` deviations of the contrast, along the way
    /// that the covariance says they move with it, and reads the ratio at each end.
    func likelihood(
      _ factor: DayFactor, contrast: [Double], where has: ([Double]) -> Bool,
      change: ([Double]) -> [Double]
    ) -> FactorLikelihood? {
      let with = rows.indices.filter { has(rows[$0]) }
      guard !with.isEmpty else { return nil }
      let changed = rows.map { sparse(change($0)) }
      func ratio(_ coefficients: [Double]) -> Double {
        mean(changed, coefficients) / mean(sparseRows, coefficients)
      }
      // The covariance that is wider for this contrast: the days as independent, or the weeks.
      let covariance = [model.covariance, model.clusterCovariance].max {
        Matrix.quadratic(contrast, $0) < Matrix.quadratic(contrast, $1)
      }!
      let deviation = Matrix.quadratic(contrast, covariance).squareRoot()
      let estimate = ratio(model.coefficients)
      var range = estimate...estimate
      if deviation > 0 {
        let direction = covariance.map { Matrix.dot($0, contrast) / deviation }
        let ends = [-z, z].map { step in
          ratio(zip(model.coefficients, direction).map { $0 + step * $1 })
        }
        range = min(ends[0], ends[1], estimate)...max(ends[0], ends[1], estimate)
      }
      return FactorLikelihood(
        factor: factor, days: with.count, played: with.count(where: { outcomes[$0] }),
        ratio: estimate, range: range)
    }

    /// The contrast of a level of a kind of day against the mean of the days: its coefficient,
    /// less the coefficients of the kind weighed by their days.
    func levelContrast(_ first: Int, levels: Int, level: Int) -> [Double] {
      var contrast = [Double](repeating: 0, count: layout.count)
      for j in 0..<levels { contrast[first + j] = (j == level ? 1 : 0) - means[first + j] }
      return contrast
    }

    let weekdayFactors = (1...7).compactMap { weekday in
      likelihood(
        .weekday(weekday), contrast: levelContrast(layout.weekday, levels: 7, level: weekday - 1),
        where: { x in x[layout.weekday + weekday - 1] == 1 }
      ) {
        var x = $0
        for j in 0..<7 { x[layout.weekday + j] = j == weekday - 1 ? 1 : 0 }
        return x
      }
    }
    let monthFactors =
      withMonths
      ? (1...12).compactMap { month in
        likelihood(
          .month(month), contrast: levelContrast(layout.month, levels: 12, level: month - 1),
          where: { x in x[layout.month + month - 1] == 1 }
        ) {
          var x = $0
          for j in 0..<12 { x[layout.month + j] = j == month - 1 ? 1 : 0 }
          return x
        }
      } : []
    let lags = [layout.yesterday, layout.week, layout.earlier]
    var afterPlay = [Double](repeating: 0, count: layout.count)
    afterPlay[layout.yesterday] = 1
    var afterQuiet = [Double](repeating: 0, count: layout.count)
    for j in lags { afterQuiet[j] = means[j] }
    let lately = [
      likelihood(.afterPlay, contrast: afterPlay, where: { x in x[layout.yesterday] == 1 }) {
        var x = $0
        x[layout.yesterday] = 1
        return x
      },
      likelihood(.afterQuiet, contrast: afterQuiet, where: { x in lags.allSatisfy { x[$0] == 0 } })
      {
        var x = $0
        for j in lags { x[j] = 0 }
        return x
      },
    ].compactMap { $0 }
    return (weekdayFactors, monthFactors, lately)
  }

  /// The numbers of a day that are not 0, with where they are.
  private static func sparse(_ x: [Double]) -> [(index: Int, value: Double)] {
    x.indices.filter { x[$0] != 0 }.map { (index: $0, value: x[$0]) }
  }

  /// The mean chance of `rows` with `coefficients`.
  private static func mean(_ rows: [[(index: Int, value: Double)]], _ coefficients: [Double])
    -> Double
  {
    var total = 0.0
    for row in rows {
      total += LogisticRegression.logistic(row.reduce(0) { $0 + $1.value * coefficients[$1.index] })
    }
    return total / Double(max(rows.count, 1))
  }
}

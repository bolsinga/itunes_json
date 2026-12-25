//
//  ListeningHistory+MonthChances.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation

extension ListeningHistory {
  /// The months before a month whose plays give its chances. An artist or album with no dated play
  /// in them has no chance.
  package static let monthChanceYear = 12
  /// The months right before a month that must be measured for it to have chances, since the
  /// numbers of a chance look most at them.
  package static let monthChanceRecentMonths = 3
  /// The fewest months tested, and the months before the first one tested that only fit the
  /// chances.
  package static let monthChanceTestMonths = 12
  /// How often the test fits the chances again, in months tested.
  package static let monthChanceRefitMonths = 12
  /// The ridge penalty of each number of a chance, which are scaled to a standard deviation of 1.
  static let monthChancePenalty = 1e-3
  /// The lower ends of the bands of the chances tested.
  static let monthChanceBands = [0, 0.1, 0.25, 0.5]
  /// The numbers of a chance.
  private static let monthChanceWidth = 6

  /// The artists or albums of months with chances, one row after another in the order of their
  /// months, with what is known of each from the months before. The test fits the chances on the
  /// rows of the months before each month, which are the first rows.
  private struct MonthChanceCases {
    /// The artist or album of each row.
    var items: [Int] = []
    /// The `monthChanceWidth` numbers of the chance of each row, before they are scaled.
    var numbers: [Double] = []
    /// Whether each row was played in its month, as 1 or 0.
    var outcomes: [Double] = []
    var playedLastMonth: [Bool] = []
    /// The share of the year before each row's month with a dated play.
    var yearShares: [Double] = []
    /// The first row of each month, and the end of the last.
    var monthStarts = [0]

    var count: Int { items.count }
    var months: Int { monthStarts.count - 1 }

    mutating func append(
      item: Int, numbers row: [Double], played: Bool, playedLastMonth: Bool, yearShare: Double
    ) {
      items.append(item)
      numbers += row
      outcomes.append(played ? 1 : 0)
      self.playedLastMonth.append(playedLastMonth)
      yearShares.append(yearShare)
    }

    mutating func endMonth() {
      monthStarts.append(items.count)
    }

    /// The `index`th number of a row.
    func number(_ index: Int, of row: Int) -> Double {
      numbers[row * ListeningHistory.monthChanceWidth + index]
    }
  }

  /// The numbers of a chance scaled to a mean of 0 and a standard deviation of 1 over the rows that
  /// fit it, and its coefficients. It is fitted by Newton's method on the likelihood with a ridge
  /// penalty, `½·λ·βⱼ²` for each coefficient, as `LogisticRegression` is, but on dense rows, from
  /// a start, and with no covariance, since the test fits it again and again on tens of thousands
  /// of rows.
  private struct MonthChanceModel {
    var means: [Double]
    var deviations: [Double]
    /// The coefficients of the scaled numbers, the first of them of the constant.
    var coefficients: [Double]

    /// Fits the first `rows` of `cases`, starting from `start`, the coefficients of an earlier fit,
    /// or nil for none. Nil when there are no rows or the curvature cannot be inverted.
    init?(fitting cases: MonthChanceCases, rows: Int, from start: [Double]?) {
      guard rows > 0 else { return nil }
      let width = ListeningHistory.monthChanceWidth
      let count = width + 1
      let total = Double(rows)
      var means = [Double](repeating: 0, count: width)
      var deviations = [Double](repeating: 0, count: width)
      // The scaled numbers of each row after a 1 for the constant, one row after another.
      var scaled = [Double](repeating: 1, count: rows * count)
      // Plain loops over buffers, since an unoptimized build is many times slower otherwise.
      cases.numbers.withUnsafeBufferPointer { numbers in
        var index = 0
        while index < rows * width {
          means[index % width] += numbers[index]
          index += 1
        }
        for j in 0..<width { means[j] /= total }
        index = 0
        while index < rows * width {
          let difference = numbers[index] - means[index % width]
          deviations[index % width] += difference * difference
          index += 1
        }
        for j in 0..<width {
          let variance = deviations[j] / total
          deviations[j] = variance > 0 ? variance.squareRoot() : 1
        }
        scaled.withUnsafeMutableBufferPointer { scaled in
          var row = 0
          while row < rows {
            var j = 0
            while j < width {
              scaled[row * count + j + 1] = (numbers[row * width + j] - means[j]) / deviations[j]
              j += 1
            }
            row += 1
          }
        }
      }
      let initial = start.flatMap { $0.count == count ? $0 : nil }
      guard
        let coefficients = Self.fit(
          rows: scaled, outcomes: Array(cases.outcomes[..<rows]), count: count,
          start: initial ?? [Double](repeating: 0, count: count))
      else { return nil }
      self.means = means
      self.deviations = deviations
      self.coefficients = coefficients
    }

    /// The penalized likelihood at `beta`, its gradient, and its curvature, `Xᵀ·W·X + λ·I`.
    private static func evaluate(
      _ beta: [Double], rows: [Double], outcomes: [Double], count: Int
    ) -> (value: Double, gradient: [Double], curvature: [[Double]]) {
      var value = 0.0
      var gradient = [Double](repeating: 0, count: count)
      var curvature = [Double](repeating: 0, count: count * count)
      rows.withUnsafeBufferPointer { rows in
        outcomes.withUnsafeBufferPointer { outcomes in
          beta.withUnsafeBufferPointer { beta in
            gradient.withUnsafeMutableBufferPointer { gradient in
              curvature.withUnsafeMutableBufferPointer { curvature in
                var index = 0
                while index < outcomes.count {
                  let base = index * count
                  var eta = 0.0
                  var j = 0
                  while j < count {
                    eta += rows[base + j] * beta[j]
                    j += 1
                  }
                  // log(1 + exp(eta)) without overflow.
                  let softplus = eta > 0 ? eta + log1p(exp(-eta)) : log1p(exp(eta))
                  value += outcomes[index] * eta - softplus
                  let p = LogisticRegression.logistic(eta)
                  let residual = outcomes[index] - p
                  let weight = p * (1 - p)
                  j = 0
                  while j < count {
                    let x = rows[base + j]
                    gradient[j] += residual * x
                    let weighted = weight * x
                    var k = j
                    while k < count {
                      curvature[j * count + k] += weighted * rows[base + k]
                      k += 1
                    }
                    j += 1
                  }
                  index += 1
                }
              }
            }
          }
        }
      }
      let penalty = ListeningHistory.monthChancePenalty
      var matrix = [[Double]](repeating: [Double](repeating: 0, count: count), count: count)
      for j in 0..<count {
        value -= 0.5 * penalty * beta[j] * beta[j]
        gradient[j] -= penalty * beta[j]
        for k in j..<count {
          matrix[j][k] = curvature[j * count + k] + (j == k ? penalty : 0)
          matrix[k][j] = matrix[j][k]
        }
      }
      return (value, gradient, matrix)
    }

    /// Newton's method from `start`, each step halved until the penalized likelihood does not fall.
    private static func fit(rows: [Double], outcomes: [Double], count: Int, start: [Double])
      -> [Double]?
    {
      var beta = start
      var current = evaluate(beta, rows: rows, outcomes: outcomes, count: count)
      for _ in 0..<100 {
        guard let step = Matrix.solve(current.curvature, current.gradient) else { return nil }
        var scale = 1.0
        var next = beta
        var trial = current
        while true {
          next = zip(beta, step).map { $0 + scale * $1 }
          trial = evaluate(next, rows: rows, outcomes: outcomes, count: count)
          if trial.value >= current.value - 1e-12 || scale < 1e-8 { break }
          scale /= 2
        }
        let change = zip(next, beta).map { abs($0 - $1) }.max() ?? 0
        beta = next
        current = trial
        if change < 1e-10 { break }
      }
      return beta
    }

    /// The chance of a row of `cases`.
    func chance(of row: Int, in cases: MonthChanceCases) -> Double {
      var eta = coefficients[0]
      for j in 0..<ListeningHistory.monthChanceWidth {
        eta += coefficients[j + 1] * (cases.number(j, of: row) - means[j]) / deviations[j]
      }
      return LogisticRegression.logistic(eta)
    }
  }

  /// The chance that each artist or album with a dated play in the `monthChanceYear` months before
  /// a month has one in it (RFC 0008, "Next month"), for the month after the last whole month in
  /// the time zone of the policy. The chance is a logistic regression of whether it was played in
  /// each month before, on the log of its dated plays the month before, its months with a play of
  /// the last 3 and of the year before, the log of the months since its last play and since its
  /// first, and its share of the months since its first with a play. It is fitted on every month
  /// whose `monthChanceRecentMonths` months before are measured and is measured itself.
  ///
  /// The chances are tested by giving each of those months, after the first
  /// `monthChanceTestMonths`, the chances fitted on the months before it, fitted again every
  /// `monthChanceRefitMonths`, and comparing their Brier score with that of simple guesses.
  /// - Parameter now: The time that is not over yet.
  package func monthChances(by subject: RankingSubject, now: Date = .now) -> MonthChances {
    guard let monthly = monthlyPlays(now: now) else {
      return MonthChances(subject: subject, month: nil)
    }
    let count = monthly.count
    let forecast = monthly.starts[count]

    // The dated plays of each artist or album in each whole month.
    var played = [[Int: Int]](repeating: [:], count: count)
    var month = 0
    for row in firstRow(notBefore: monthly.starts[0])..<firstRow(notBefore: forecast) {
      while dates[row] >= monthly.starts[month + 1] { month += 1 }
      played[month][key(of: songIndices[row], by: subject), default: 0] += 1
    }

    let year = Self.monthChanceYear
    let recent = Self.monthChanceRecentMonths
    func hasChances(_ month: Int) -> Bool {
      month >= year && (month - recent..<month).allSatisfy { monthly.measured[$0] }
        && (month == count || monthly.measured[month])
    }

    // The rows of the months with chances before the month of the chances, and of that month, and
    // the first and last months with a play of each artist or album, and its months with a play,
    // before the month.
    var fitted = MonthChanceCases()
    var next = MonthChanceCases()
    var first = [Int: Int]()
    var last = [Int: Int]()
    var monthsPlayed = [Int: Int]()
    for month in 0...count {
      if hasChances(month) {
        var items = Set<Int>()
        for earlier in month - year..<month { items.formUnion(played[earlier].keys) }
        for item in items.sorted() {
          let inYear = (month - year..<month).count { played[$0][item] != nil }
          let inRecent = (month - recent..<month).count { played[$0][item] != nil }
          let lastMonthPlays = played[month - 1][item] ?? 0
          let since = Double(month - (first[item] ?? month))
          let numbers = [
            log1p(Double(lastMonthPlays)), Double(inRecent), Double(inYear),
            log1p(Double(month - 1 - (last[item] ?? month - 1))), log1p(since),
            since > 0 ? Double(monthsPlayed[item] ?? 0) / since : 0,
          ]
          let yearShare = Double(inYear) / Double(year)
          if month < count {
            fitted.append(
              item: item, numbers: numbers, played: played[month][item] != nil,
              playedLastMonth: lastMonthPlays > 0, yearShare: yearShare)
          } else {
            next.append(
              item: item, numbers: numbers, played: false, playedLastMonth: lastMonthPlays > 0,
              yearShare: yearShare)
          }
        }
        if month < count { fitted.endMonth() } else { next.endMonth() }
      }
      guard month < count else { break }
      for item in played[month].keys {
        if first[item] == nil { first[item] = month }
        last[item] = month
        monthsPlayed[item, default: 0] += 1
      }
    }

    let (score, tested) = test(fitted)

    // The chances of the month start from the last fit of the test, which is close.
    guard next.months > 0,
      let model = MonthChanceModel(fitting: fitted, rows: fitted.count, from: tested)
    else {
      return MonthChances(subject: subject, month: next.months > 0 ? forecast : nil, score: score)
    }
    let items = (0..<next.count).map { row in
      let item = next.items[row]
      let named = self.item(at: item, plays: 0, by: subject)
      return MonthChanceItem(
        id: item, title: named.title, artist: named.artist,
        chance: model.chance(of: row, in: next), monthsPlayed: Int(next.number(2, of: row)),
        lastMonth: monthly.starts[last[item] ?? 0])
    }
    .sorted {
      $0.chance != $1.chance
        ? $0.chance > $1.chance : isBefore($0.id, plays: 0, $1.id, plays: 0, by: subject)
    }
    return MonthChances(subject: subject, month: forecast, items: items, score: score)
  }

  /// Tests the chances on the months of `cases` after the first `monthChanceTestMonths`, or nil
  /// when there are fewer than `monthChanceTestMonths` of them to test, and the coefficients of
  /// its last fit. Each fit starts from the one before.
  private func test(_ cases: MonthChanceCases) -> (
    score: MonthChanceScore?, coefficients: [Double]?
  ) {
    let start = Self.monthChanceTestMonths
    guard cases.months - start >= Self.monthChanceTestMonths else { return (nil, nil) }
    // How many rows before each row were played, were played the month before, and both.
    var playedBefore = [0]
    var afterBefore = [0]
    var bothBefore = [0]
    for row in 0..<cases.count {
      let played = cases.outcomes[row] == 1
      let after = cases.playedLastMonth[row]
      playedBefore.append(playedBefore[row] + (played ? 1 : 0))
      afterBefore.append(afterBefore[row] + (after ? 1 : 0))
      bothBefore.append(bothBefore[row] + (played && after ? 1 : 0))
    }
    func rate(_ hits: Int, of all: Int) -> Double? {
      all > 0 ? Double(hits) / Double(all) : nil
    }
    var model: MonthChanceModel?
    var baseRate = 0.0
    var lastMonthRates = (played: 0.0, notPlayed: 0.0)
    var total = 0
    var sums = (brier: 0.0, baseRate: 0.0, lastMonth: 0.0, yearShare: 0.0)
    let lowers = Self.monthChanceBands
    var bands = Array(repeating: (cases: 0, chance: 0.0, played: 0), count: lowers.count)
    for index in start..<cases.months {
      let rows = cases.monthStarts[index]
      if (index - start) % Self.monthChanceRefitMonths == 0 {
        model = MonthChanceModel(fitting: cases, rows: rows, from: model?.coefficients)
        baseRate = rate(playedBefore[rows], of: rows) ?? 0
        let after = afterBefore[rows]
        lastMonthRates = (
          rate(bothBefore[rows], of: after) ?? baseRate,
          rate(playedBefore[rows] - bothBefore[rows], of: rows - after) ?? baseRate
        )
      }
      guard let model else { return (nil, nil) }
      for row in rows..<cases.monthStarts[index + 1] {
        let outcome = cases.outcomes[row]
        let chance = model.chance(of: row, in: cases)
        total += 1
        sums.brier += pow(chance - outcome, 2)
        sums.baseRate += pow(baseRate - outcome, 2)
        sums.lastMonth += pow(
          (cases.playedLastMonth[row] ? lastMonthRates.played : lastMonthRates.notPlayed)
            - outcome, 2)
        sums.yearShare += pow(cases.yearShares[row] - outcome, 2)
        let band = lowers.lastIndex { $0 <= chance } ?? 0
        bands[band].cases += 1
        bands[band].chance += chance
        bands[band].played += outcome == 1 ? 1 : 0
      }
    }
    guard total > 0 else { return (nil, model?.coefficients) }
    let rows = Double(total)
    let score = MonthChanceScore(
      months: cases.months - start, cases: total, brier: sums.brier / rows,
      baseRateBrier: sums.baseRate / rows, lastMonthBrier: sums.lastMonth / rows,
      yearShareBrier: sums.yearShare / rows,
      bands: lowers.indices.compactMap { index in
        let band = bands[index]
        guard band.cases > 0 else { return nil }
        return MonthChanceBand(
          lower: lowers[index], upper: index + 1 < lowers.count ? lowers[index + 1] : 1,
          cases: band.cases, meanChance: band.chance / Double(band.cases),
          played: Double(band.played) / Double(band.cases))
      })
    return (score, model?.coefficients)
  }
}

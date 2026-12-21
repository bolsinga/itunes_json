//
//  FadeFit.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Dispatch
import Foundation
import Synchronization

/// How an album fades after it is added (RFC 0008, Step 5). Its share of the plays of each month
/// is a floor it settles at plus a part that halves every half-life, `b + a·2^(−t/h)`, with `t` the
/// months since it was added. The plays of a month have the mean of that share of the library's
/// plays, and are negative binomial, with a variance of `μ + μ²/k`: listening comes in runs, so a
/// busy month varies far more than Poisson plays would, and a quiet one less so. One `k` is
/// estimated for all of the albums. At each half-life on a grid, `a` and `b` that fit best are found, which gives
/// the likelihood of each half-life, and the albums are fitted together: a prior over the
/// half-lives is fitted to all of them, so an album with few plays borrows from the others.
enum FadeFit {
  /// The half-lives, in months, that are tried: 41 from a week to 20 years, each about 18% longer
  /// than the one before.
  static let halfLives: [Double] = (0..<41).map { 0.25 * pow(960, Double($0) / 40) }

  /// The months of an album: its plays, the plays of the library that it is a share of (less in
  /// its first month, which is only partly after it was added), and its age in months at the
  /// middle of each.
  struct Months {
    var plays: [Double]
    var exposure: [Double]
    var ages: [Double]
  }

  /// The best curve at a half-life: the part that fades, the floor, and the log likelihood.
  struct Curve: Equatable {
    var start: Double
    var floor: Double
    var logLikelihood: Double
  }

  /// The best curve at each half-life of `halfLives`, and how much more the months vary than the
  /// model says at the best of them, the Pearson χ² over its degrees of freedom.
  struct Profile {
    /// The indices in `halfLives` that are fitted, all of them unless the profile is coarse.
    var indices: [Int]
    /// The curve of each of `indices`.
    var curves: [Curve]
    var dispersion: Double

    /// The place in `curves` of the half-life with the highest likelihood.
    var bestCurve: Int {
      curves.indices.max { curves[$0].logLikelihood < curves[$1].logLikelihood } ?? 0
    }

    /// The index in `halfLives` of the half-life with the highest likelihood.
    var best: Int { indices.isEmpty ? 0 : indices[bestCurve] }
  }

  /// The variance of plays with the mean `mean`: `μ + μ²/k`, or `μ` for Poisson plays, whose `k`
  /// has no end.
  static func variance(_ mean: Double, shape: Double) -> Double {
    shape.isFinite ? mean * (1 + mean / shape) : mean
  }

  /// The profile of an album at every `every`th half-life of `halfLives`.
  static func profile(of months: Months, shape: Double = .infinity, every: Int = 1) -> Profile {
    let indices = Array(stride(from: 0, to: halfLives.count, by: max(every, 1)))
    var curves = [Curve]()
    var previous: Curve?
    for index in indices {
      let halfLife = halfLives[index]
      let decay = months.ages.map { exp(-M_LN2 * $0 / halfLife) }
      let curve = fit(months, decay: decay, shape: shape, from: previous)
      curves.append(curve)
      previous = curve
    }
    var profile = Profile(indices: indices, curves: curves, dispersion: 1)
    let best = curves[profile.bestCurve]
    let decay = months.ages.map { exp(-M_LN2 * $0 / halfLives[profile.best]) }
    var chi = 0.0
    var count = 0
    for index in months.plays.indices where months.exposure[index] > 0 {
      let mean = months.exposure[index] * (best.start * decay[index] + best.floor)
      count += 1
      guard mean > 0 else { continue }
      chi +=
        (months.plays[index] - mean) * (months.plays[index] - mean)
        / variance(mean, shape: shape)
    }
    profile.dispersion = count > 3 ? chi / Double(count - 3) : 1
    return profile
  }

  /// The log likelihood of the plays for the part that fades `a` and the floor `b`, less what
  /// does not depend on them: `Σ y·log μ − μ` for Poisson plays, and
  /// `Σ y·log μ − (y + k)·log(μ + k)` for negative binomial ones. A month with plays and a mean
  /// of none is impossible.
  private static func logLikelihood(
    _ months: Months, decay: [Double], start a: Double, floor b: Double, shape: Double
  ) -> Double {
    // The buffers keep a debug build from checking every index of the hot loop.
    months.plays.withUnsafeBufferPointer { plays in
      months.exposure.withUnsafeBufferPointer { exposure in
        decay.withUnsafeBufferPointer { decay in
          var total = 0.0
          let finite = shape.isFinite
          for index in 0..<plays.count {
            let mean = exposure[index] * (a * decay[index] + b)
            let count = plays[index]
            if count > 0 {
              guard mean > 0 else { return -.infinity }
              total += count * log(mean)
            }
            total -= finite ? (count + shape) * log(mean + shape) : mean
          }
          return total
        }
      }
    }
  }

  /// The best `a ≥ 0` and `b ≥ 0` for a decay: the best with only a floor, the best with only a
  /// fade, and Newton's method from inside (or from `previous`, the best at the half-life before),
  /// whichever has the highest likelihood. The steps are Fisher scoring, Newton's method with the
  /// expected information, and each is halved until it does not lower the likelihood.
  static func fit(
    _ months: Months, decay: [Double], shape: Double = .infinity, from previous: Curve? = nil
  ) -> Curve {
    let plays = months.plays.reduce(0, +)
    let exposure = months.exposure.reduce(0, +)
    let faded = zip(months.exposure, decay).reduce(0) { $0 + $1.0 * $1.1 }
    guard plays > 0, exposure > 0 else { return Curve(start: 0, floor: 0, logLikelihood: 0) }

    var candidates = [Curve]()
    let floorOnly = plays / exposure
    candidates.append(
      Curve(
        start: 0, floor: floorOnly,
        logLikelihood: logLikelihood(
          months, decay: decay, start: 0, floor: floorOnly, shape: shape)))
    if faded > 0 {
      let fadeOnly = plays / faded
      candidates.append(
        Curve(
          start: fadeOnly, floor: 0,
          logLikelihood: logLikelihood(
            months, decay: decay, start: fadeOnly, floor: 0, shape: shape)))
    }

    var a = previous.map { max($0.start, 1e-12) } ?? (faded > 0 ? plays / (2 * faded) : 0)
    var b = previous.map { max($0.floor, 1e-12) } ?? plays / (2 * exposure)
    var current = logLikelihood(months, decay: decay, start: a, floor: b, shape: shape)
    if faded > 0, current.isFinite {
      for _ in 0..<30 {
        var gradient = (a: 0.0, b: 0.0)
        var hessian = (aa: 0.0, ab: 0.0, bb: 0.0)
        months.plays.withUnsafeBufferPointer { plays in
          months.exposure.withUnsafeBufferPointer { exposures in
            decay.withUnsafeBufferPointer { decays in
              for index in 0..<plays.count {
                let exposure = exposures[index]
                let decay = decays[index]
                let mean = exposure * (a * decay + b)
                guard exposure > 0, mean > 0 else { continue }
                let variance = shape.isFinite ? mean * (1 + mean / shape) : mean
                let ratio = (plays[index] - mean) / variance
                gradient.a += ratio * exposure * decay
                gradient.b += ratio * exposure
                let weight = exposure * exposure / variance
                hessian.aa += weight * decay * decay
                hessian.ab += weight * decay
                hessian.bb += weight
              }
            }
          }
        }
        // The step is the inverse of the information times the gradient.
        let determinant = hessian.aa * hessian.bb - hessian.ab * hessian.ab
        guard determinant > 1e-300 else { break }
        let stepA = (hessian.bb * gradient.a - hessian.ab * gradient.b) / determinant
        let stepB = (hessian.aa * gradient.b - hessian.ab * gradient.a) / determinant
        // Halve the step until it stays inside and does not lower the likelihood.
        var scale = 1.0
        var moved = false
        while scale > 1e-6 {
          let nextA = a + scale * stepA
          let nextB = b + scale * stepB
          if nextA > 0, nextB > 0 {
            let value = logLikelihood(
              months, decay: decay, start: nextA, floor: nextB, shape: shape)
            if value >= current {
              moved =
                abs(nextA - a) > 1e-9 * max(a, 1e-12) || abs(nextB - b) > 1e-9 * max(b, 1e-12)
              a = nextA
              b = nextB
              current = value
              break
            }
          }
          scale /= 2
        }
        if !moved { break }
      }
      if current.isFinite {
        candidates.append(Curve(start: a, floor: b, logLikelihood: current))
      }
    }
    return candidates.max { $0.logLikelihood < $1.logLikelihood } ?? candidates[0]
  }

  /// The prior over `halfLives` that fits the albums best: a normal on the log of the half-life,
  /// whose mean and deviation are fitted by expectation–maximization. Each album's posterior is
  /// worked out from the prior, and the prior gets the mean and the deviation of the log
  /// half-lives over all of the posteriors. A normal is smooth, so it does not fall into the spikes
  /// of a prior with a free weight at each half-life, which pulled long half-lives too short.
  /// `logLikelihoods` has a row for each album.
  static func prior(_ logLikelihoods: [[Double]], rounds: Int = 200) -> [Double] {
    let logs = halfLives.map { log($0) }
    func normal(mean: Double, deviation: Double) -> [Double] {
      let weights = logs.map { exp(-0.5 * pow(($0 - mean) / deviation, 2)) }
      let total = weights.reduce(0, +)
      return weights.map { $0 / total }
    }
    var mean = logs.reduce(0, +) / Double(logs.count)
    var deviation = 2.0
    var prior = normal(mean: mean, deviation: deviation)
    guard !logLikelihoods.isEmpty else { return prior }
    for _ in 0..<rounds {
      var first = 0.0
      var second = 0.0
      for row in logLikelihoods {
        let posterior = posterior(row, prior: prior)
        for index in logs.indices {
          first += posterior[index] * logs[index]
          second += posterior[index] * logs[index] * logs[index]
        }
      }
      let count = Double(logLikelihoods.count)
      let nextMean = first / count
      // The deviation is kept from collapsing below the spacing of the grid.
      let nextDeviation = max((second / count - nextMean * nextMean).squareRoot(), 0.1)
      let moved = abs(nextMean - mean) + abs(nextDeviation - deviation)
      mean = nextMean
      deviation = nextDeviation
      prior = normal(mean: mean, deviation: deviation)
      if moved < 1e-6 { break }
    }
    return prior
  }

  /// The posterior over `halfLives` of an album, from its log likelihoods and the prior.
  static func posterior(_ logLikelihoods: [Double], prior: [Double]) -> [Double] {
    let top = logLikelihoods.max() ?? 0
    let weights = zip(logLikelihoods, prior).map { $1 * exp($0 - top) }
    let total = weights.reduce(0, +)
    return total > 0 ? weights.map { $0 / total } : prior
  }

  /// What the fit says of an album: the middle of its half-life, its range, and the curve at the
  /// half-life of the grid nearest the middle, for drawing.
  struct Result {
    var halfLife: Double
    var range: ClosedRange<Double>
    var curve: Curve
    var curveHalfLife: Double
  }

  /// The profiles of the albums, worked out at the same time, since each is its own.
  static func profiles(of albums: [Months], shape: Double = .infinity, every: Int = 1)
    -> [Profile]
  {
    let profiles = Mutex([Profile?](repeating: nil, count: albums.count))
    DispatchQueue.concurrentPerform(iterations: albums.count) { index in
      let profile = profile(of: albums[index], shape: shape, every: every)
      profiles.withLock { $0[index] = profile }
    }
    return profiles.withLock { $0.compactMap { $0 } }
  }

  /// The `k` of the variance `μ + μ²/k` of all of the albums, by the method of moments on their
  /// best Poisson curves: `Σ μ² / Σ ((y − μ)² − y)`. It has no end when the months vary no more
  /// than Poisson plays, and is at least 0.2.
  static func shape(of albums: [Months], profiles: [Profile]) -> Double {
    var squares = 0.0
    var excess = 0.0
    for (months, profile) in zip(albums, profiles) {
      let curve = profile.curves[profile.bestCurve]
      let halfLife = halfLives[profile.best]
      for index in months.plays.indices where months.exposure[index] > 0 {
        let decay = exp(-M_LN2 * months.ages[index] / halfLife)
        let mean = months.exposure[index] * (curve.start * decay + curve.floor)
        let plays = months.plays[index]
        squares += mean * mean
        excess += (plays - mean) * (plays - mean) - plays
      }
    }
    guard excess > 0 else { return .infinity }
    return max(squares / excess, 0.2)
  }

  /// Fits the albums together, each with its range at `level`, and gives the middle half-life of
  /// the prior, a typical album's, and the `k` of the months.
  ///
  /// The `k` is from the best Poisson curves, and the albums are fitted again with it. What an
  /// album varies more still is in its dispersion, by which its likelihood is divided. An album's
  /// dispersion from a few months is often too small by chance, so none is less than the tenth
  /// percentile of all of them.
  /// The share of the prior that is the fitted normal. The rest is flat.
  static let robustShare = 0.5

  static func fitTogether(_ albums: [Months], level: Double) -> (
    typical: Double, shape: Double, results: [Result]
  ) {
    // A coarse profile is enough to find each album's best Poisson curve.
    let shape = shape(of: albums, profiles: profiles(of: albums, every: 4))
    let profiles = profiles(of: albums, shape: shape)
    let dispersions = profiles.map(\.dispersion).sorted()
    let floor = dispersions.isEmpty ? 1 : max(1, dispersions[(dispersions.count - 1) / 10])
    let scaled = profiles.map { profile in
      let dispersion = max(floor, profile.dispersion)
      return profile.curves.map { $0.logLikelihood / dispersion }
    }
    let fitted = prior(scaled)
    // Half of the prior is flat over the grid, so an album whose months say much is not pulled
    // into the fitted normal, which comes out too narrow when the months vary a lot.
    let prior = fitted.map { robustShare * $0 + (1 - robustShare) / Double(fitted.count) }
    let tail = (1 - level) / 2
    let results = profiles.indices.map { index in
      let posterior = posterior(scaled[index], prior: prior)
      let halfLife = quantile(0.5, of: posterior)
      let nearest =
        halfLives.indices.min {
          abs(log(halfLives[$0] / halfLife)) < abs(log(halfLives[$1] / halfLife))
        } ?? 0
      return Result(
        halfLife: halfLife,
        range: quantile(tail, of: posterior)...quantile(1 - tail, of: posterior),
        curve: profiles[index].curves[nearest], curveHalfLife: halfLives[nearest])
    }
    return (quantile(0.5, of: fitted), shape, results)
  }

  /// The half-life at which the posterior reaches `p`, between the points of the grid on the log
  /// scale, each point having the mass of the half of the way to its neighbors.
  static func quantile(_ p: Double, of posterior: [Double]) -> Double {
    let logs = halfLives.map { log($0) }
    var cumulative = 0.0
    for index in posterior.indices {
      let next = cumulative + posterior[index]
      if next >= p {
        let low = index > 0 ? (logs[index - 1] + logs[index]) / 2 : logs[index]
        let high = index < logs.count - 1 ? (logs[index] + logs[index + 1]) / 2 : logs[index]
        let share = posterior[index] > 0 ? (p - cumulative) / posterior[index] : 0
        return exp(low + share * (high - low))
      }
      cumulative = next
    }
    return halfLives[halfLives.count - 1]
  }
}

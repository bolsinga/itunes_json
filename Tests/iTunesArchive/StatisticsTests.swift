//
//  StatisticsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The reference values are from scipy 1.13.1:
///
///     from scipy import special, stats
///     special.digamma(x), special.polygamma(1, x)
///     q = stats.beta.ppf(p, aA, aB); (bB / bA) * q / (1 - q)
///
/// and numpy, for the fit: `s = counts / counts.sum(); m = s.mean(); v = s.var(ddof=1) - m / n`.
struct StatisticsTests {
  private static let special = 1e-12

  @Test(arguments: [
    (1.0, -0.5772156649015329), (0.5, -1.9635100260214235), (0.1, -10.423754940411076),
    (3.7, 1.1671535393615113), (50.0, 3.9019896734278925),
  ])
  func digamma(_ x: Double, _ expected: Double) {
    #expect(abs(SpecialFunctions.digamma(x) - expected) < Self.special * max(1, abs(expected)))
  }

  @Test(arguments: [
    (1.0, Double.pi * Double.pi / 6), (0.5, Double.pi * Double.pi / 2), (0.1, 101.43329915079275),
    (3.7, 0.31003785767003833), (50.0, 0.020201333226697128),
  ])
  func trigamma(_ x: Double, _ expected: Double) {
    #expect(abs(SpecialFunctions.trigamma(x) - expected) < Self.special * max(1, abs(expected)))
  }

  @Test func theFitIsTheMethodOfMoments() throws {
    let counts: [Double] = [12, 0, 3, 40, 7, 1, 0, 25, 9, 2]
    let prior = try #require(GammaPoisson.fit(counts: counts, plays: 99))
    #expect(abs(prior.shape - 0.6109502701205155) < 1e-12)
    #expect(abs(prior.rate - 6.109502701205154) < 1e-12)
    #expect(abs(prior.mean - 0.1) < 1e-15)
  }

  @Test func itemsThatDifferNoMoreThanChanceAreAlmostAllTypical() throws {
    // Each has its share exactly, so the shares vary less than the Poisson noise would make them.
    let prior = try #require(GammaPoisson.fit(counts: [10, 10, 10, 10], plays: 40))
    #expect(prior.shape == GammaPoisson.flatShape)
    #expect(abs(prior.mean - 0.25) < 1e-15)
    #expect(GammaPoisson.fit(counts: [], plays: 40) == nil)
    #expect(GammaPoisson.fit(counts: [3], plays: 0) == nil)
    #expect(GammaPoisson.fit(counts: [0, 0], plays: 10) == nil)
  }

  /// The range of the ratio of two Gamma variables, from the normal on the log, against the exact
  /// one from the Beta quantile, as `(aA, bA, aB, bB, lower, upper)`.
  @Test(arguments: [
    (3.0, 100.0, 5.0, 120.0, 0.1773415266281263, 2.3163656741272747),
    (10.0, 1000.0, 40.0, 1000.0, 0.13009391115550653, 0.4257900208837164),
    (250.0, 5000.0, 120.0, 4000.0, 1.3927331896025739, 2.008117320707862),
  ])
  func theRangeIsCloseToTheExactOne(
    _ arguments: (Double, Double, Double, Double, Double, Double)
  ) {
    let (aA, bA, aB, bB, lower, upper) = arguments
    let ratio = GammaPoisson.ratio(
      lately: aA, of: bA, before: aB, of: bB, prior: GammaPrior(shape: 0, rate: 0),
      z: ListeningHistory.changeZ)
    #expect(abs(log(ratio.lower) - log(lower)) < 0.06)
    #expect(abs(log(ratio.upper) - log(upper)) < 0.06)
  }

  /// With very few plays the normal on the log is not the exact range, but the end that decides
  /// rising, or falling, is further from 1 than the exact one, so it errs on the side of not
  /// calling a change.
  @Test func withFewPlaysTheEndThatDecidesIsSafe() {
    let rising = GammaPoisson.ratio(
      lately: 1.5, of: 50, before: 0.5, of: 60, prior: GammaPrior(shape: 0, rate: 0),
      z: ListeningHistory.changeZ)
    #expect(rising.lower < 0.3554514833628583)
    let falling = GammaPoisson.ratio(
      lately: 0.5, of: 60, before: 1.5, of: 50, prior: GammaPrior(shape: 0, rate: 0),
      z: ListeningHistory.changeZ)
    #expect(falling.upper > 1 / 0.3554514833628583)
  }

  @Test func thePriorPullsAFewPlaysTowardTypical() {
    let prior = GammaPrior(shape: 2, rate: 200)  // a typical share of 1%
    // 2 plays to 4 of 100 each is twice the share, and is not sure.
    let few = GammaPoisson.ratio(
      lately: 4, of: 100, before: 2, of: 100, prior: prior, z: ListeningHistory.changeZ)
    #expect(few.estimate > 1 && few.estimate < 2 && few.lower < 1)
    // 200 to 400 of 10,000 each is sure.
    let many = GammaPoisson.ratio(
      lately: 400, of: 10_000, before: 200, of: 10_000, prior: prior,
      z: ListeningHistory.changeZ)
    #expect(many.lower > 1.5 && many.estimate < 2)
  }
}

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
///     special.betainc(a, b, x), stats.beta.ppf(p, a, b)
///     q = stats.beta.ppf(p, aA, aB); (bB / bA) * q / (1 - q)  # p = 0.005, 0.5 and 0.995
///
/// and numpy, for the fit: `s = counts / counts.sum(); m = s.mean(); v = s.var(ddof=1) - m / n`.
struct StatisticsTests {
  // numpy, by the same reweighted least squares run to convergence:
  //   plays [3, 5, 4, 8, 9, 12, 15], library [100, 110, 90, 120, 100, 105, 95]
  //   slope 0.2720987931340161, se 0.0735872234497886, dispersion 0.0431414473282604
  @Test func thePoissonTrendIsTheMaximumLikelihoodLine() throws {
    let fit = try #require(
      PoissonTrend.fit(
        plays: [3, 5, 4, 8, 9, 12, 15], offsets: [100, 110, 90, 120, 100, 105, 95].map { log($0) }))
    #expect(abs(fit.slope - 0.2720987931340161) < 1e-9)
    #expect(abs(fit.standardError - 0.0735872234497886) < 1e-9)
    #expect(abs(fit.dispersion - 0.0431414473282604) < 1e-9)
    #expect(fit.count == 7)
  }

  @Test func aDoublingEachPeriodHasTheSlopeOfLogTwo() throws {
    let fit = try #require(
      PoissonTrend.fit(plays: [10, 20, 40, 80, 160], offsets: Array(repeating: 0, count: 5)))
    #expect(abs(fit.slope - log(2)) < 1e-9 && fit.dispersion < 1e-9)
    // The intercept is at the middle period, which has 40.
    #expect(abs(fit.intercept - log(40)) < 1e-9)
  }

  @Test func playsWithNoBestLineHaveNoFit() {
    #expect(
      PoissonTrend.fit(plays: [0, 0, 0, 0, 0, 0, 9], offsets: Array(repeating: 0, count: 7)) == nil)
    #expect(PoissonTrend.fit(plays: [0, 0, 0], offsets: [0, 0, 0]) == nil)
    #expect(PoissonTrend.fit(plays: [1, 2], offsets: [0, 0]) == nil)
  }

  // scipy 1.13.1: stats.t.ppf(0.995, 5), (0.995, 9), (0.995, 21)
  @Test(arguments: [
    (5.0, 4.032142983557535), (9.0, 3.2498355415921254), (21.0, 2.831359558017186),
  ])
  func studentsT(degrees: Double, expected: Double) {
    #expect(abs(PoissonTrend.studentQuantile(level: 0.99, degrees: degrees) - expected) < 1e-9)
  }

  @Test func theRangeIsTheSlopeAndTTimesTheScaledError() {
    let fit = PoissonTrend.Fit(
      intercept: 0, slope: 0.2, standardError: 0.05, dispersion: 4, count: 7)
    let range = PoissonTrend.range(of: fit, dispersion: 4, level: 0.99)
    let half = 4.032142983557535 * 2 * 0.05
    #expect(
      abs(range.lowerBound - (0.2 - half)) < 1e-9 && abs(range.upperBound - (0.2 + half)) < 1e-9)
  }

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

  @Test(arguments: [
    (0.3, 2.0, 5.0, 0.5798250000000003), (0.9, 0.5, 0.5, 0.7951672353008665),
    (0.01, 3.0, 1000.0, 0.9973643953455793), (0.5, 250.0, 120.0, 3.9797881999553695e-12),
    (0.999, 1500.0, 2.5, 0.6995230892576063),
  ])
  func incompleteBeta(_ x: Double, _ a: Double, _ b: Double, _ expected: Double) {
    #expect(abs(SpecialFunctions.incompleteBeta(x, a, b) - expected) < 1e-10 * expected)
  }

  @Test(arguments: [
    (0.005, 3.0, 5.0, 0.055299349980566265), (0.995, 1500.0, 2.5, 0.9998628306825424),
    (0.5, 0.5, 0.5, 0.4999999999999999),
  ])
  func inverseIncompleteBeta(_ p: Double, _ a: Double, _ b: Double, _ expected: Double) {
    #expect(abs(SpecialFunctions.inverseIncompleteBeta(p, a, b) - expected) < 1e-10 * expected)
  }

  /// The median and the 99% range of the ratio of two Gamma variables, as
  /// `(aA, bA, aB, bB, lower, median, upper)`.
  @Test(arguments: [
    (3.0, 100.0, 5.0, 120.0, 0.07024364805434867, 0.6871369041198818, 4.71213399162967),
    (10.0, 1000.0, 40.0, 1000.0, 0.08736835708998411, 0.24374987049800909, 0.5715545704863653),
    (250.0, 5000.0, 120.0, 4000.0, 1.2589319508607466, 1.6690788117513113, 2.2342589722049655),
    (1.5, 50.0, 0.5, 60.0, 0.06480419793130944, 6.153212172599382, 77813.06903499582),
  ])
  func theRangeIsExact(_ arguments: (Double, Double, Double, Double, Double, Double, Double)) {
    let (aA, bA, aB, bB, lower, median, upper) = arguments
    let ratio = GammaPoisson.ratio(
      lately: aA, of: bA, before: aB, of: bB, prior: GammaPrior(shape: 0, rate: 0), level: 0.99,
      screen: false)
    #expect(abs(ratio.lower / lower - 1) < 1e-9)
    #expect(abs(ratio.estimate / median - 1) < 1e-9)
    #expect(abs(ratio.upper / upper - 1) < 1e-8)
  }

  @Test func thePriorPullsAFewPlaysTowardTypical() {
    let prior = GammaPrior(shape: 2, rate: 200)  // a typical share of 1%
    // 2 plays to 4 of 100 each is twice the share, and is not sure.
    let few = GammaPoisson.ratio(
      lately: 4, of: 100, before: 2, of: 100, prior: prior, level: 0.99)
    #expect(few.estimate > 1 && few.estimate < 2 && few.lower < 1)
    // 200 to 400 of 10,000 each is sure.
    let many = GammaPoisson.ratio(
      lately: 400, of: 10_000, before: 200, of: 10_000, prior: prior, level: 0.99)
    #expect(many.lower > 1.5 && many.estimate < 2)
  }

  @Test func theNormalQuantile() {
    #expect(abs(GammaPoisson.normalQuantile(0.995) - 2.5758293035489004) < 1e-12)
    #expect(abs(GammaPoisson.normalQuantile(0.95) - 1.6448536269514722) < 1e-12)
    #expect(abs(GammaPoisson.normalQuantile(0.5)) < 1e-12)
  }

  @Test func aRangeWithOneWellInsideIsNotWorkedOutExactly() {
    let screened = GammaPoisson.ratio(
      lately: 3, of: 100, before: 5, of: 120, prior: GammaPrior(shape: 0, rate: 0), level: 0.99)
    let exact = GammaPoisson.ratio(
      lately: 3, of: 100, before: 5, of: 120, prior: GammaPrior(shape: 0, rate: 0), level: 0.99,
      screen: false)
    #expect(screened.lower < 1 && screened.upper > 1)
    #expect(exact.lower < 1 && exact.upper > 1)
    #expect(abs(log(screened.lower) - log(exact.lower)) < 0.25)
  }
}

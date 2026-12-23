//
//  ListeningDayLikelihoodTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// How much more likely than usual a day is (RFC 0008, Step 4): the regression, its calibration
/// and the days it is worked out from.
struct ListeningDayLikelihoodTests {
  // MARK: The regression

  @Test func withNoPenaltyOneKindOfDayFitsItsLogOdds() throws {
    // A 2 × 2 table: 30 of 100 days with the factor have a play, and 10 of 100 without it. Its
    // log odds ratio is log((30·90)/(70·10)), with a variance of 1/30 + 1/70 + 1/10 + 1/90.
    var rows = [[Double]]()
    var outcomes = [Bool]()
    for index in 0..<200 {
      let factor = index < 100
      rows.append([1, factor ? 1 : 0])
      outcomes.append(factor ? index < 30 : index < 110)
    }
    let model = try #require(
      LogisticRegression.fit(
        rows: rows, outcomes: outcomes, clusters: Array(0..<200), penalties: [0, 0]))
    #expect(abs(model.coefficients[0] - log(10.0 / 90)) < 1e-8)
    #expect(abs(model.coefficients[1] - log(30.0 * 90 / (70 * 10))) < 1e-8)
    let variance = 1.0 / 30 + 1.0 / 70 + 1.0 / 10 + 1.0 / 90
    #expect(abs(model.covariance[1][1] - variance) < 1e-8)
    // With a cluster for each day, the sandwich is near the curvature's.
    #expect(abs(model.clusterCovariance[1][1] / variance - 1) < 0.05)
  }

  @Test func aPenaltyKeepsAKindOfDayWithNoPlayFinite() throws {
    var rows = [[Double]]()
    var outcomes = [Bool]()
    for index in 0..<140 {
      let factor = index % 7 == 0
      rows.append([1, factor ? 1 : 0])
      outcomes.append(!factor && index % 3 == 0)
    }
    let model = try #require(
      LogisticRegression.fit(
        rows: rows, outcomes: outcomes, clusters: rows.indices.map { $0 / 7 }, penalties: [0, 1]))
    #expect(model.coefficients[1] < -0.5 && model.coefficients[1] > -5)
  }

  @Test func theLinearAlgebraSolvesAndInverts() throws {
    let a = [[4.0, 2, 0.6], [2, 5, 1], [0.6, 1, 3]]
    let x = try #require(Matrix.solve(a, [1, 2, 3]))
    let back = a.map { Matrix.dot($0, x) }
    #expect(zip(back, [1.0, 2, 3]).allSatisfy { abs($0 - $1) < 1e-12 })
    let inverse = try #require(Matrix.inverse(a))
    let identity = Matrix.multiply(a, inverse)
    for i in 0..<3 {
      for j in 0..<3 { #expect(abs(identity[i][j] - (i == j ? 1 : 0)) < 1e-12) }
    }
    #expect(Matrix.cholesky([[1, 2], [2, 1]]) == nil)
  }

  // MARK: The calibration

  /// Whether each of `days` days has a play. A day after a play has one with the chance `after`,
  /// and a day after none with the chance `otherwise`, so the days come in runs. A Saturday's
  /// chances are `saturday` times as much.
  private func days(
    _ days: Int, after: Double, otherwise: Double, saturday: Double = 1, random: inout SplitMix64
  ) -> (played: [Bool], weekdays: [Int], months: [Int]) {
    var played = [Bool]()
    var weekdays = [Int]()
    var months = [Int]()
    var before = false
    for day in 0..<days {
      let weekday = day % 7 + 1
      let chance = min((before ? after : otherwise) * (weekday == 7 ? saturday : 1), 1)
      let now = random.unit() < chance
      played.append(now)
      weekdays.append(weekday)
      months.append(day / 31 % 12 + 1)
      before = now
    }
    return (played, weekdays, months)
  }

  /// The share of the ranges of the weekdays and of the months that leave out 1, over `runs`
  /// seeded windows of `count` days in runs of about two days, with no weekday or month.
  private func called(days count: Int, runs: Int, seed: UInt64) throws -> (
    weekdays: Double, months: Double
  ) {
    var random = SplitMix64(state: seed)
    var weekdays = (ranges: 0, called: 0)
    var months = (ranges: 0, called: 0)
    for _ in 0..<runs {
      let days = days(count, after: 0.5, otherwise: 0.12, random: &random)
      let factors = try #require(
        DayFactors.fit(
          played: days.played, first: 28, weekdays: days.weekdays, months: days.months,
          withMonths: count - 28 >= ListeningHistory.dayLikelihoodMonthDays, level: 0.99))
      for factor in factors.weekdays {
        weekdays.ranges += 1
        if factor.differs { weekdays.called += 1 }
      }
      for factor in factors.months {
        months.ranges += 1
        if factor.differs { months.called += 1 }
      }
      // The runs are found: a day after a play is more likely than usual.
      #expect(factors.lately.first { $0.factor == .afterPlay }?.ratio ?? 0 > 1.5)
    }
    return (
      Double(weekdays.called) / Double(max(weekdays.ranges, 1)),
      Double(months.called) / Double(max(months.ranges, 1))
    )
  }

  @Test func daysInRunsWithNoWeekdayCallFewWeekdays() throws {
    let called = try called(days: 393, runs: 60, seed: 1_101)
    // A 99% range calls about 1 in 100, and the penalty pulls a little more in.
    #expect(called.weekdays < 0.015)
    #expect(called.months == 0)
  }

  @Test func threeYearsInRunsWithNoMonthCallFewMonths() throws {
    let called = try called(days: 28 + 3 * 365, runs: 40, seed: 1_102)
    #expect(called.weekdays < 0.015)
    #expect(called.months < 0.02)
  }

  @Test func aSaturdayThreeTimesAsLikelyIsCalled() throws {
    var random = SplitMix64(state: 1_109)
    var found = 0
    for _ in 0..<20 {
      let days = days(392, after: 0.3, otherwise: 0.08, saturday: 3, random: &random)
      let factors = try #require(
        DayFactors.fit(
          played: days.played, first: 28, weekdays: days.weekdays, months: days.months,
          withMonths: false, level: 0.99))
      let saturday = try #require(factors.weekdays.first { $0.factor == .weekday(7) })
      if saturday.range.lowerBound > 1 { found += 1 }
      #expect(saturday.range.contains(saturday.ratio))
    }
    #expect(found >= 18)
  }

  // MARK: The days

  /// Daily snapshots from January 1, 2022 for 120 days, after one a month before whose
  /// gap hides plays, and artist 0 played on every Saturday and every fifth other day.
  private func history() throws -> ListeningHistory {
    let start = 1_640_995_200.0  // Saturday, January 1, 2022.
    let snapshots =
      [try #require("2021-12-01T12:00:00Z".iso8601Date)]
      + (0..<120).map { Date(timeIntervalSince1970: start + Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: .all(timeZone: .gmt),
      songs: [ListeningHistory.Song(id: "1", name: "S", duration: 1000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)], artists: ["X"],
      snapshotDates: snapshots)
    // The month's gap hides plays: the play in it was one of 3, so the days start after it.
    builder.append(
      date: try #require("2021-12-15T12:00:00Z".iso8601Date), song: 0, plays: 3, snapshot: 1)
    for day in 1..<120 where day % 7 == 0 || day % 5 == 0 {
      builder.append(
        date: Date(timeIntervalSince1970: start + Double(day) * 86_400 + 3_600), song: 0,
        plays: 1, snapshot: day)
    }
    return builder.finish()
  }

  private let now = "2030-01-01T00:00:00Z".iso8601Date ?? .now

  @Test func theDaysStartFourWeeksIntoTheDaysWithTimes() throws {
    let likelihood = try history().dayLikelihood(of: 0, by: .artist, now: now)
    // The days with times are January 2 to April 30, and the first 28 are only the weeks before.
    #expect(likelihood.window?.start == "2022-01-30T00:00:00Z".iso8601Date)
    #expect(likelihood.window?.end == "2022-05-01T00:00:00Z".iso8601Date)
    #expect(likelihood.days == 91)
    #expect(likelihood.title == "X")
    #expect(likelihood.weekdays.count == 7 && likelihood.months.isEmpty)
    let saturday = try #require(likelihood.weekdays.first { $0.factor == .weekday(7) })
    #expect(saturday.days == 13 && saturday.played == 13)
    #expect(saturday.ratio > 1.5)
  }

  @Test func theGridCountsEachWeekdayOfEachMonth() throws {
    let likelihood = try history().dayLikelihood(of: 0, by: .artist, now: now)
    #expect(likelihood.grid.reduce(0) { $0 + $1.days } == 91)
    #expect(likelihood.grid.reduce(0) { $0 + $1.played } == likelihood.played)
    // The Saturdays of February 2022 are the 5th, 12th, 19th and 26th, and each has a play.
    let february = try #require(likelihood.cell(weekday: 7, month: 2))
    #expect(february.days == 4 && february.played == 4 && february.share == 1)
    // The days start on Sunday, January 30, so January has a Sunday and a Monday.
    #expect(likelihood.cell(weekday: 1, month: 1)?.days == 1)
    #expect(likelihood.cell(weekday: 7, month: 1) == nil)
    #expect(likelihood.cell(weekday: 1, month: 6) == nil)
  }

  @Test func tooFewDaysHaveNoFactors() throws {
    let likelihood = try history().dayLikelihood(of: 0, by: .artist, days: 30, now: now)
    #expect(likelihood.days == 30 && !likelihood.isFitted)
  }
}

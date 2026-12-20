//
//  LongRunWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// What the Drift report says, in plain words, for the rows, VoiceOver and the Markdown alike.
enum LongRunWording {
  /// "artist" or "album".
  static func thing(_ subject: RankingSubject) -> String {
    subject == .album ? "album" : "artist"
  }

  /// "year" or "half-year", and their plurals.
  static func unit(_ period: LongRunPeriod) -> String {
    period == .year ? "year" : "half-year"
  }

  static func units(_ period: LongRunPeriod) -> String { unit(period) + "s" }

  /// A change each year as a percent, "30%", which is clearer than "1.3×" for small changes.
  static func percent(ofChange ratio: Double) -> String {
    guard ratio.isFinite else { return "no upper end" }
    let change = abs(ratio - 1) * 100
    return change < 1 ? "<1%" : change.rounded().formatted() + "%"
  }

  /// "Drifted Away" or "Drifted Toward", the headings of the lists.
  static func heading(growing: Bool) -> String {
    growing ? "Drifted Toward" : "Drifted Away"
  }

  /// How far the share drifted over the periods of an item, on the line that fits best, as "Down to
  /// about 35% of the share it had in 2019" or "Up to about 4.2× the share it had in 2015". The year
  /// is the one that the middle of its first period is in.
  static func drift(for trend: ItemTrend, timeZone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let year = calendar.component(
      .year, from: trend.first.start.addingTimeInterval(trend.first.duration / 2))
    let change = trend.change
    if change < 1 {
      let percent = (change * 100).rounded()
      let shown = percent < 1 ? "<1%" : percent.formatted() + "%"
      return "Down to about \(shown) of the share it had in \(year)"
    }
    let shown =
      change < 10
      ? change.formatted(.number.precision(.fractionLength(1))) : change.rounded().formatted()
    return "Up to about \(shown)× the share it had in \(year)"
  }

  /// The drift each year and its range, as ("30% more", "12% to 60% more").
  private static func yearly(for trend: ItemTrend) -> (each: String, range: String) {
    if trend.range.lowerBound > 1 {
      let upper =
        trend.range.upperBound.isFinite
        ? "to \(percent(ofChange: trend.range.upperBound)) more" : "more and up"
      return (
        "\(percent(ofChange: trend.perYear)) more",
        "\(percent(ofChange: trend.range.lowerBound)) \(upper)"
      )
    }
    return (
      "\(percent(ofChange: trend.perYear)) less",
      "\(percent(ofChange: trend.range.upperBound)) to \(percent(ofChange: trend.range.lowerBound)) less"
    )
  }

  /// The drift each year, with its range, as "About 30% more each year (99% range 12% to 60%
  /// more)".
  static func words(for trend: ItemTrend, level: Double) -> String {
    let yearly = yearly(for: trend)
    return "About \(yearly.each) each year (\(percent(level)) range \(yearly.range))"
  }

  /// The drift and its words each year, as "Down to about 35% of the share it had in 2019 (about
  /// 13% less each year, 99% range 7% to 19% less)".
  static func detail(for trend: ItemTrend, level: Double, timeZone: TimeZone) -> String {
    let yearly = yearly(for: trend)
    return
      "\(drift(for: trend, timeZone: timeZone)) (about \(yearly.each) each year, \(percent(level)) range \(yearly.range))"
  }

  /// A level as "99%".
  private static func percent(_ level: Double) -> String {
    (level * 100).rounded().formatted() + "%"
  }

  /// The years, months or days of some periods, as "2016–2025", "Jul 2016 – Jun 2026" or "Dec 19,
  /// 2015 – Dec 18, 2026". The last day is the one before the end of the last period.
  static func span(from first: DateInterval, to last: DateInterval, timeZone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let end = last.end.addingTimeInterval(-1)
    let onFirstDays =
      calendar.component(.day, from: first.start) == 1
      && calendar.component(.day, from: last.end) == 1
    guard onFirstDays else {
      let style = Date.FormatStyle(timeZone: timeZone).month(.abbreviated).day().year()
      return "\(first.start.formatted(style)) – \(end.formatted(style))"
    }
    let startMonth = calendar.component(.month, from: first.start)
    let endMonth = calendar.component(.month, from: end)
    if startMonth == 1 && endMonth == 12 {
      let startYear = calendar.component(.year, from: first.start)
      let endYear = calendar.component(.year, from: end)
      return startYear == endYear ? String(startYear) : "\(startYear)–\(endYear)"
    }
    let style = Date.FormatStyle(timeZone: timeZone).month(.abbreviated).year()
    return "\(first.start.formatted(style)) – \(end.formatted(style))"
  }

  /// "1,234 plays, 2016–2025".
  static func playsAndSpan(of trend: ItemTrend, timeZone: TimeZone) -> String {
    "\(ChangesWording.plays(trend.plays)) plays, \(span(from: trend.first, to: trend.last, timeZone: timeZone))"
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(for trend: ItemTrend, level: Double, timeZone: TimeZone) -> String
  {
    "\(drift(for: trend, timeZone: timeZone)). \(words(for: trend, level: level)). \(playsAndSpan(of: trend, timeZone: timeZone))."
  }

  /// "Artists by year, 2015–2025".
  static func title(of longRun: LongRun, timeZone: TimeZone) -> String {
    let name = ChangesWording.name(of: longRun.subject)
    let by = longRun.period == .year ? "by year" : "by half-year"
    guard let first = longRun.periods.first, let last = longRun.periods.last else {
      return "\(name) \(by)"
    }
    return "\(name) \(by), \(span(from: first, to: last, timeZone: timeZone))"
  }

  /// A warning when so many plays are estimated that the trends are less sure, or nil.
  static func warning(for longRun: LongRun) -> String? {
    guard longRun.estimatedShare > ChangesWording.warningShare else { return nil }
    return
      "\(longRun.estimatedShare.formatted(.percent.precision(.fractionLength(0)))) of these plays have no time and are estimated, because the snapshots are far apart, so these trends are less sure."
  }

  /// What a list says when nothing is in it.
  static func nothing(growing: Bool, subject: RankingSubject) -> String {
    "No \(thing(subject)) clearly drifted \(growing ? "toward" : "away")."
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, growing: Bool) -> String? {
    guard count > 0 else { return nil }
    return "…and \(count.formatted()) more clearly drifted \(growing ? "toward" : "away")."
  }

  /// When an item is followed from.
  static func wait(_ months: Int, period: LongRunPeriod) -> String {
    switch months {
    case 0: "the first full \(unit(period)) after its first song was added"
    case 12: "the first \(unit(period)) that starts a year or more after its first song was added"
    case let months where months.isMultiple(of: 12):
      "the first \(unit(period)) that starts \(months / 12) years or more after its first song was added"
    default:
      "the first \(unit(period)) that starts \(months) months or more after its first song was added"
    }
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for longRun: LongRun) -> [String] {
    let thing = thing(longRun.subject)
    let unit = unit(longRun.period)
    let units = units(longRun.period)
    let level = (longRun.level * 100).rounded().formatted()
    var notes = [
      "Each \(unit) counts an \(thing)'s share of all your listening, so playing more music overall is not drifting toward everything.",
      "The drift is the steady change that fits its \(units) best, and its range is as wide as its plays vary from \(unit) to \(unit). In the chart, the line is its share each \(unit) and the dashed line is the drift.",
      "An \(thing) is followed from \(wait(longRun.waitMonths, period: longRun.period)), and is judged once it has \(longRun.atLeast) \(units).",
    ]
    if longRun.alignment == .latest {
      notes.append(
        "The \(units) are counted back from the latest snapshot, so your latest listening is in.")
    }
    if longRun.unsureGrowing > 0 || longRun.unsureFading > 0 {
      notes.append(
        "You drifted toward \(longRun.unsureGrowing.formatted()) more \(thing)s and away from \(longRun.unsureFading.formatted()), but not clearly enough to be sure."
      )
    }
    if longRun.tooFewPeriods > 0 {
      notes.append(
        "\(longRun.tooFewPeriods.formatted()) more have fewer than \(longRun.atLeast) \(units) to judge."
      )
    }
    if longRun.tooSparse > 0 {
      notes.append(
        "\(longRun.tooSparse.formatted()) more were played in too few of their \(units) to show a trend."
      )
    }
    notes.append(
      "Each range holds the real trend \(level) times in 100, so with hundreds of \(thing)s a few may be listed by chance, and a run of \(units) that goes one way by chance can look like a drift."
    )
    if longRun.estimatedShare >= ChangesWording.noteShare
      && longRun.estimatedShare <= ChangesWording.warningShare
    {
      notes.append(
        "\(longRun.estimatedShare.formatted(.percent.precision(.fractionLength(0)))) of these plays have no time and are estimated from the snapshots."
      )
    }
    return notes
  }
}

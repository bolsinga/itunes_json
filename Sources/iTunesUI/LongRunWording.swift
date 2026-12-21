//
//  LongRunWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// What the Drift report says, in plain words, for the rows, VoiceOver and the Markdown alike. Each
/// is in `locale`, which a view gives from its environment and the Markdown from its own. A sentence
/// that names artists or albums, or years or half-years, is written out for each, so that a
/// translation never has a noun put into it.
enum LongRunWording {
  /// A number of periods: "7 years" or "7 half-years".
  static func periods(_ count: Int, of period: LongRunPeriod, locale: Locale = .current) -> String {
    count.formatted((period == .year ? CountFormatStyle.years : .halfYears).locale(locale))
  }

  /// A change each year as a percent, "30%", which is clearer than "1.3×" for small changes.
  static func percent(ofChange ratio: Double, locale: Locale = .current) -> String {
    let style = RoughPercentFormatStyle(locale: locale)
    guard ratio.isFinite else { return ratio.formatted(style) }
    return abs(ratio - 1).formatted(style)
  }

  /// "Drifted Away" or "Drifted Toward", the headings of the lists.
  static func heading(growing: Bool, locale: Locale = .current) -> String {
    growing
      ? String(
        localized: LocalizedStringResource(
          "Drifted Toward", locale: locale, bundle: #bundle,
          comment:
            "The heading of the artists or albums whose share of the listening grew over the years."
        ))
      : String(
        localized: LocalizedStringResource(
          "Drifted Away", locale: locale, bundle: #bundle,
          comment:
            "The heading of the artists or albums whose share of the listening shrank over the years."
        ))
  }

  /// How far the share drifted over the periods of an item, on the line that fits best, as "Down to
  /// about 35% of the share it had in 2019" or "Up to about 4.2× the share it had in 2015". The year
  /// is the one that the middle of its first period is in.
  static func drift(for trend: ItemTrend, timeZone: TimeZone, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let year = String(
      calendar.component(
        .year, from: trend.first.start.addingTimeInterval(trend.first.duration / 2)))
    let change = trend.change
    if change < 1 {
      let shown = change.formatted(RoughPercentFormatStyle(locale: locale))
      return String(
        localized: LocalizedStringResource(
          "Down to about \(shown) of the share it had in \(year)", locale: locale, bundle: #bundle,
          comment:
            "How far a share of the listening fell. The first variable is a percentage; the second is a year."
        ))
    }
    let shown = change.formatted(RatioFormatStyle(locale: locale))
    return String(
      localized: LocalizedStringResource(
        "Up to about \(shown) the share it had in \(year)", locale: locale, bundle: #bundle,
        comment:
          "How far a share of the listening grew. The first variable is how many times as much, such as 4.2×; the second is a year."
      ))
  }

  /// The drift each year, with its range, as "About 30% more each year (99% range 12% to 60%
  /// more)".
  static func words(for trend: ItemTrend, level: Double, locale: Locale = .current) -> String {
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let each = percent(ofChange: trend.perYear, locale: locale)
    if trend.range.lowerBound > 1 {
      let lower = percent(ofChange: trend.range.lowerBound, locale: locale)
      guard trend.range.upperBound.isFinite else {
        return String(
          localized: LocalizedStringResource(
            "About \(each) more each year (\(level) range \(lower) more and up)", locale: locale,
            bundle: #bundle,
            comment:
              "A drift up with no upper end. The variables are the change each year (30%), the level (99%) and the lower end (12%)."
          ))
      }
      let upper = percent(ofChange: trend.range.upperBound, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "About \(each) more each year (\(level) range \(lower) to \(upper) more)",
          locale: locale, bundle: #bundle,
          comment:
            "A drift up. The variables are the change each year (30%), the level (99%), and the range (12%, 60%)."
        ))
    }
    let lower = percent(ofChange: trend.range.upperBound, locale: locale)
    let upper = percent(ofChange: trend.range.lowerBound, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "About \(each) less each year (\(level) range \(lower) to \(upper) less)", locale: locale,
        bundle: #bundle,
        comment:
          "A drift down. The variables are the change each year (13%), the level (99%), and the range (7%, 19%)."
      ))
  }

  /// The drift and its words each year, as "Down to about 35% of the share it had in 2019 (about
  /// 13% less each year, 99% range 7% to 19% less)".
  static func detail(
    for trend: ItemTrend, level: Double, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let drift = drift(for: trend, timeZone: timeZone, locale: locale)
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let each = percent(ofChange: trend.perYear, locale: locale)
    if trend.range.lowerBound > 1 {
      let lower = percent(ofChange: trend.range.lowerBound, locale: locale)
      guard trend.range.upperBound.isFinite else {
        return String(
          localized: LocalizedStringResource(
            "\(drift) (about \(each) more each year, \(level) range \(lower) more and up)",
            locale: locale, bundle: #bundle,
            comment:
              "A drift up with no upper end, in a table. The variables are the drift in words, the change each year (30%), the level (99%) and the lower end (12%)."
          ))
      }
      let upper = percent(ofChange: trend.range.upperBound, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "\(drift) (about \(each) more each year, \(level) range \(lower) to \(upper) more)",
          locale: locale, bundle: #bundle,
          comment:
            "A drift up, in a table. The variables are the drift in words, the change each year (30%), the level (99%), and the range (12%, 60%)."
        ))
    }
    let lower = percent(ofChange: trend.range.upperBound, locale: locale)
    let upper = percent(ofChange: trend.range.lowerBound, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(drift) (about \(each) less each year, \(level) range \(lower) to \(upper) less)",
        locale: locale, bundle: #bundle,
        comment:
          "A drift down, in a table. The variables are the drift in words, the change each year (13%), the level (99%), and the range (7%, 19%)."
      ))
  }

  /// The years, months or days of some periods, as "2016 – 2025", "Jul 2016 – Jun 2026" or
  /// "Dec 19, 2015 – Dec 18, 2026".
  static func span(
    from first: DateInterval, to last: DateInterval, timeZone: TimeZone,
    locale: Locale = .current
  ) -> String {
    DateInterval(start: first.start, end: last.end).formatted(
      PeriodSpanFormatStyle(timeZone: timeZone, locale: locale))
  }

  /// "1,234 plays, 2016 – 2025".
  static func playsAndSpan(of trend: ItemTrend, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let plays = Int(trend.plays.rounded()).formatted(.plays.locale(locale))
    let span = span(from: trend.first, to: trend.last, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(plays), \(span)", locale: locale, bundle: #bundle,
        comment:
          "The plays of an artist or album and its years. The first variable is a number of plays, such as 1,234 plays; the second is a range of years."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for trend: ItemTrend, level: Double, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let drift = drift(for: trend, timeZone: timeZone, locale: locale)
    let words = words(for: trend, level: level, locale: locale)
    let plays = playsAndSpan(of: trend, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(drift). \(words). \(plays).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a drift: the drift, its change each year, and its plays and years."
      ))
  }

  /// "Artists by year, 2015 – 2025".
  static func title(of longRun: LongRun, timeZone: TimeZone, locale: Locale = .current) -> String {
    guard let first = longRun.periods.first, let last = longRun.periods.last else {
      return switch (longRun.subject == .album, longRun.period) {
      case (false, .year):
        String(
          localized: LocalizedStringResource(
            "Artists by year", locale: locale, bundle: #bundle,
            comment: "The title of the drift of artists by year."))
      case (false, .halfYear):
        String(
          localized: LocalizedStringResource(
            "Artists by half-year", locale: locale, bundle: #bundle,
            comment: "The title of the drift of artists by half-year."))
      case (true, .year):
        String(
          localized: LocalizedStringResource(
            "Albums by year", locale: locale, bundle: #bundle,
            comment: "The title of the drift of albums by year."))
      case (true, .halfYear):
        String(
          localized: LocalizedStringResource(
            "Albums by half-year", locale: locale, bundle: #bundle,
            comment: "The title of the drift of albums by half-year."))
      }
    }
    let span = span(from: first, to: last, timeZone: timeZone, locale: locale)
    return switch (longRun.subject == .album, longRun.period) {
    case (false, .year):
      String(
        localized: LocalizedStringResource(
          "Artists by year, \(span)", locale: locale, bundle: #bundle,
          comment: "The title of the drift of artists by year. The variable is a range of years."))
    case (false, .halfYear):
      String(
        localized: LocalizedStringResource(
          "Artists by half-year, \(span)", locale: locale, bundle: #bundle,
          comment:
            "The title of the drift of artists by half-year. The variable is a range of months."
        ))
    case (true, .year):
      String(
        localized: LocalizedStringResource(
          "Albums by year, \(span)", locale: locale, bundle: #bundle,
          comment: "The title of the drift of albums by year. The variable is a range of years."))
    case (true, .halfYear):
      String(
        localized: LocalizedStringResource(
          "Albums by half-year, \(span)", locale: locale, bundle: #bundle,
          comment:
            "The title of the drift of albums by half-year. The variable is a range of months."
        ))
    }
  }

  /// A warning when so many plays are estimated that the trends are less sure, or nil.
  static func warning(for longRun: LongRun, locale: Locale = .current) -> String? {
    guard longRun.estimatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: longRun.estimatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of these plays have no time and are estimated, because the snapshots are far apart, so these trends are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment: "A warning over the drift. The variable is a percentage of the plays."))
  }

  /// What a list says when nothing is in it.
  static func nothing(growing: Bool, subject: RankingSubject, locale: Locale = .current) -> String {
    switch (subject == .album, growing) {
    case (false, false):
      String(
        localized: LocalizedStringResource(
          "No artist clearly drifted away.", locale: locale, bundle: #bundle,
          comment: "What the list of artists drifted away from says when it is empty."))
    case (false, true):
      String(
        localized: LocalizedStringResource(
          "No artist clearly drifted toward.", locale: locale, bundle: #bundle,
          comment: "What the list of artists drifted toward says when it is empty."))
    case (true, false):
      String(
        localized: LocalizedStringResource(
          "No album clearly drifted away.", locale: locale, bundle: #bundle,
          comment: "What the list of albums drifted away from says when it is empty."))
    case (true, true):
      String(
        localized: LocalizedStringResource(
          "No album clearly drifted toward.", locale: locale, bundle: #bundle,
          comment: "What the list of albums drifted toward says when it is empty."))
    }
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, growing: Bool, locale: Locale = .current) -> String? {
    guard count > 0 else { return nil }
    return growing
      ? String(
        localized: LocalizedStringResource(
          "…and \(count) more clearly drifted toward.", locale: locale, bundle: #bundle,
          comment: "Under a list cut short. The variable is how many more were drifted toward."))
      : String(
        localized: LocalizedStringResource(
          "…and \(count) more clearly drifted away.", locale: locale, bundle: #bundle,
          comment: "Under a list cut short. The variable is how many more were drifted away from."
        ))
  }

  /// When an item is followed from, as "the first full year after its first song was added".
  static func wait(_ months: Int, period: LongRunPeriod, locale: Locale = .current) -> String {
    switch (months, period) {
    case (0, .year):
      String(
        localized: LocalizedStringResource(
          "the first full year after its first song was added", locale: locale, bundle: #bundle,
          comment: "When an artist or album is followed from, put into a note."))
    case (0, .halfYear):
      String(
        localized: LocalizedStringResource(
          "the first full half-year after its first song was added", locale: locale,
          bundle: #bundle, comment: "When an artist or album is followed from, put into a note."))
    case (12, .year):
      String(
        localized: LocalizedStringResource(
          "the first year that starts a year or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment: "When an artist or album is followed from, put into a note."))
    case (12, .halfYear):
      String(
        localized: LocalizedStringResource(
          "the first half-year that starts a year or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment: "When an artist or album is followed from, put into a note."))
    case (let months, .year) where months.isMultiple(of: 12):
      String(
        localized: LocalizedStringResource(
          "the first year that starts \(months / 12) years or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment:
            "When an artist or album is followed from, put into a note. The variable is a number of years."
        ))
    case (let months, .halfYear) where months.isMultiple(of: 12):
      String(
        localized: LocalizedStringResource(
          "the first half-year that starts \(months / 12) years or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment:
            "When an artist or album is followed from, put into a note. The variable is a number of years."
        ))
    case (let months, .year):
      String(
        localized: LocalizedStringResource(
          "the first year that starts \(months) months or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment:
            "When an artist or album is followed from, put into a note. The variable is a number of months."
        ))
    case (let months, .halfYear):
      String(
        localized: LocalizedStringResource(
          "the first half-year that starts \(months) months or more after its first song was added",
          locale: locale, bundle: #bundle,
          comment:
            "When an artist or album is followed from, put into a note. The variable is a number of months."
        ))
    }
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for longRun: LongRun, locale: Locale = .current) -> [String] {
    let album = longRun.subject == .album
    let year = longRun.period == .year
    let level = ChangesWording.timesIn100(longRun.level)
    let wait = wait(longRun.waitMonths, period: longRun.period, locale: locale)
    let atLeast = periods(longRun.atLeast, of: longRun.period, locale: locale)
    var notes = [String]()
    let share: String =
      switch (album, year) {
      case (false, true):
        String(
          localized: LocalizedStringResource(
            "Each year counts an artist’s share of all your listening, so playing more music overall is not drifting toward everything.",
            locale: locale, bundle: #bundle, comment: "A note under the drift of artists by year."
          ))
      case (false, false):
        String(
          localized: LocalizedStringResource(
            "Each half-year counts an artist’s share of all your listening, so playing more music overall is not drifting toward everything.",
            locale: locale, bundle: #bundle,
            comment: "A note under the drift of artists by half-year."))
      case (true, true):
        String(
          localized: LocalizedStringResource(
            "Each year counts an album’s share of all your listening, so playing more music overall is not drifting toward everything.",
            locale: locale, bundle: #bundle, comment: "A note under the drift of albums by year."))
      case (true, false):
        String(
          localized: LocalizedStringResource(
            "Each half-year counts an album’s share of all your listening, so playing more music overall is not drifting toward everything.",
            locale: locale, bundle: #bundle,
            comment: "A note under the drift of albums by half-year."))
      }
    notes.append(share)
    notes.append(
      year
        ? String(
          localized: LocalizedStringResource(
            "The drift is the steady change that fits its years best, and its range is as wide as its plays vary from year to year. In the chart, the line is its share each year and the dashed line is the drift.",
            locale: locale, bundle: #bundle, comment: "A note under the drift by year."))
        : String(
          localized: LocalizedStringResource(
            "The drift is the steady change that fits its half-years best, and its range is as wide as its plays vary from half-year to half-year. In the chart, the line is its share each half-year and the dashed line is the drift.",
            locale: locale, bundle: #bundle, comment: "A note under the drift by half-year.")))
    notes.append(
      album
        ? String(
          localized: LocalizedStringResource(
            "An album is followed from \(wait), and is judged once it has \(atLeast).",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of albums. The first variable is when it is followed from, such as the first full year after its first song was added; the second is a number of periods, such as 7 years."
          ))
        : String(
          localized: LocalizedStringResource(
            "An artist is followed from \(wait), and is judged once it has \(atLeast).",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of artists. The first variable is when it is followed from, such as the first full year after its first song was added; the second is a number of periods, such as 7 years."
          )))
    if longRun.alignment == .latest {
      notes.append(
        year
          ? String(
            localized: LocalizedStringResource(
              "The years are counted back from the latest snapshot, so your latest listening is in.",
              locale: locale, bundle: #bundle, comment: "A note under the drift by year."))
          : String(
            localized: LocalizedStringResource(
              "The half-years are counted back from the latest snapshot, so your latest listening is in.",
              locale: locale, bundle: #bundle, comment: "A note under the drift by half-year.")))
    }
    if longRun.unsureGrowing > 0 || longRun.unsureFading > 0 {
      notes.append(
        album
          ? String(
            localized: LocalizedStringResource(
              "You drifted toward \(longRun.unsureGrowing) more albums and away from \(longRun.unsureFading), but not clearly enough to be sure.",
              locale: locale, bundle: #bundle,
              comment: "A note under the drift of albums. The variables are numbers of albums."))
          : String(
            localized: LocalizedStringResource(
              "You drifted toward \(longRun.unsureGrowing) more artists and away from \(longRun.unsureFading), but not clearly enough to be sure.",
              locale: locale, bundle: #bundle,
              comment: "A note under the drift of artists. The variables are numbers of artists."))
      )
    }
    if longRun.tooFewPeriods > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(longRun.tooFewPeriods) more have fewer than \(atLeast) to judge.", locale: locale,
            bundle: #bundle,
            comment:
              "A note under the drift. The first variable is a number of artists or albums; the second is a number of periods, such as 7 years."
          )))
    }
    if longRun.tooSparse > 0 {
      notes.append(
        year
          ? String(
            localized: LocalizedStringResource(
              "\(longRun.tooSparse) more were played in too few of their years to show a trend.",
              locale: locale, bundle: #bundle,
              comment:
                "A note under the drift by year. The variable is a number of artists or albums."
            ))
          : String(
            localized: LocalizedStringResource(
              "\(longRun.tooSparse) more were played in too few of their half-years to show a trend.",
              locale: locale, bundle: #bundle,
              comment:
                "A note under the drift by half-year. The variable is a number of artists or albums."
            )))
    }
    let chance: String =
      switch (album, year) {
      case (false, true):
        String(
          localized: LocalizedStringResource(
            "Each range holds the real trend \(level) times in 100, so with hundreds of artists a few may be listed by chance, and a run of years that goes one way by chance can look like a drift.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of artists by year. The variable is a number, such as 99."
          ))
      case (false, false):
        String(
          localized: LocalizedStringResource(
            "Each range holds the real trend \(level) times in 100, so with hundreds of artists a few may be listed by chance, and a run of half-years that goes one way by chance can look like a drift.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of artists by half-year. The variable is a number, such as 99."
          ))
      case (true, true):
        String(
          localized: LocalizedStringResource(
            "Each range holds the real trend \(level) times in 100, so with hundreds of albums a few may be listed by chance, and a run of years that goes one way by chance can look like a drift.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of albums by year. The variable is a number, such as 99."
          ))
      case (true, false):
        String(
          localized: LocalizedStringResource(
            "Each range holds the real trend \(level) times in 100, so with hundreds of albums a few may be listed by chance, and a run of half-years that goes one way by chance can look like a drift.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the drift of albums by half-year. The variable is a number, such as 99."
          ))
      }
    notes.append(chance)
    if longRun.estimatedShare >= ChangesWording.noteShare
      && longRun.estimatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: longRun.estimatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of these plays have no time and are estimated from the snapshots. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the changes or the drift. The variable is a percentage of the plays."
          )))
    }
    return notes
  }
}

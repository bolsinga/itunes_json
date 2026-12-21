//
//  DayLikelihoodWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// What the factors of an artist or album say (RFC 0008, Step 4), for the rows, VoiceOver and the
/// Markdown alike. Each is in `locale`, which a view gives from its environment and the Markdown
/// from its own.
enum DayLikelihoodWording {
  /// "Stereolab, Dec 20, 2025 – Dec 19, 2026", or the name alone when there are no days.
  static func title(of likelihood: DayLikelihood, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let name = ReportWording.name(
      likelihood.title, artist: likelihood.artist, album: nil, locale: locale)
    guard let window = likelihood.window else { return name }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(name), \(days)", locale: locale, bundle: #bundle,
        comment:
          "The title of how likely a day is to have a play of an artist or album. The variables are its name and a range of days."
      ))
  }

  /// "A usual day: About 1 day in 4. On 91 of 365 days."
  static func usual(of likelihood: DayLikelihood, locale: Locale = .current) -> String {
    let chance = Double(likelihood.played) / Double(max(likelihood.days, 1))
    let item = ItemDayChance(
      id: likelihood.id, title: likelihood.title, days: likelihood.played, chance: chance,
      range: chance...chance)
    let words = DayChanceWording.chance(of: item, locale: locale)
    let days = days(likelihood.played, of: likelihood.days, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "A usual day: \(words). \(days).", locale: locale, bundle: #bundle,
        comment:
          "The chance of a usual day with a play. The first variable is a chance, such as About 1 day in 4; the second is days, such as On 91 of 365 days."
      ))
  }

  /// "On 20 of 52 days".
  static func days(_ played: Int, of days: Int, locale: Locale = .current) -> String {
    let played = played.formatted(.number.locale(locale))
    let all = days.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "On \(played) of \(all)", locale: locale, bundle: #bundle,
        comment:
          "The days with a play of an artist or album. The first variable is a number; the second is a number of days, such as 365 days."
      ))
  }

  /// The name of a factor: "Saturday", "December", "After a play the day before" or "After none
  /// in the 28 days before".
  static func name(of factor: DayFactor, locale: Locale = .current) -> String {
    switch factor {
    case .weekday(let weekday):
      var calendar = Calendar(identifier: .gregorian)
      calendar.locale = locale
      return calendar.standaloneWeekdaySymbols[weekday - 1]
    case .month(let month):
      var calendar = Calendar(identifier: .gregorian)
      calendar.locale = locale
      return calendar.standaloneMonthSymbols[month - 1]
    case .afterPlay:
      return String(
        localized: LocalizedStringResource(
          "After a play the day before", locale: locale, bundle: #bundle,
          comment: "A kind of day: the day before it had a play of the artist or album."))
    case .afterQuiet:
      let days = ListeningHistory.dayLookBack.formatted(.days.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "After none in the \(days) before", locale: locale, bundle: #bundle,
          comment:
            "A kind of day: none of the days before it had a play of the artist or album. The variable is a number of days, such as 28 days."
        ))
    }
  }

  /// A ratio as "1.8×" from 1 up, and as "40%" below it.
  private static func multiple(_ ratio: Double, locale: Locale) -> String {
    ratio >= 1
      ? ratio.formatted(RatioFormatStyle(locale: locale))
      : ratio.formatted(RoughPercentFormatStyle(locale: locale))
  }

  /// "About 1.8× as likely", "About 40% as likely", or "Not clearly different, about 1.1×" when
  /// the range has 1 in it.
  static func likely(_ factor: FactorLikelihood, locale: Locale = .current) -> String {
    let ratio = multiple(factor.ratio, locale: locale)
    guard factor.differs else {
      return String(
        localized: LocalizedStringResource(
          "Not clearly different, about \(ratio)", locale: locale, bundle: #bundle,
          comment:
            "A kind of day whose range has no change in it. The variable is a ratio, such as 1.1× or 90%."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "About \(ratio) as likely", locale: locale, bundle: #bundle,
        comment:
          "How likely a kind of day is to have a play, against a usual day. The variable is a ratio, such as 1.8× or 40%."
      ))
  }

  /// "99% range 1.2× to 2.6×".
  static func range(of factor: FactorLikelihood, level: Double, locale: Locale = .current)
    -> String
  {
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let lower = multiple(factor.range.lowerBound, locale: locale)
    let upper = multiple(factor.range.upperBound, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(level) range \(lower) to \(upper)", locale: locale, bundle: #bundle,
        comment:
          "The range of how likely a kind of day is. The variables are the level (99%) and the ends of the range (60%, 1.5×)."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for factor: FactorLikelihood, level: Double, locale: Locale = .current
  ) -> String {
    let likely = likely(factor, locale: locale)
    let range = range(of: factor, level: level, locale: locale)
    let days = days(factor.played, of: factor.days, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(likely), \(range). \(days).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a kind of day. The variables are how likely it is, its range and its days."
      ))
  }

  /// The heading of the weekdays, the months or the weeks before.
  static func heading(of section: DayLikelihoodSection, locale: Locale = .current) -> String {
    switch section {
    case .weekdays:
      String(
        localized: LocalizedStringResource(
          "Weekdays", locale: locale, bundle: #bundle,
          comment: "The heading of how likely each weekday is to have a play."))
    case .months:
      String(
        localized: LocalizedStringResource(
          "Months", locale: locale, bundle: #bundle,
          comment: "The heading of how likely each month is to have a play."))
    case .lately:
      String(
        localized: LocalizedStringResource(
          "The Days Before", locale: locale, bundle: #bundle,
          comment: "The heading of how likely a day is after plays, or none, on the days before."
        ))
    }
  }

  /// The heading of the grid of the chance by weekday and month.
  static func gridHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "By Weekday and Month", locale: locale, bundle: #bundle,
        comment: "The heading of the grid of the share of days with a play by weekday and month."))
  }

  /// The heading of the column of each weekday over all of the months.
  static func allMonths(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "All Months", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the share of days with a play of each weekday."))
  }

  /// The name of the row of each month over all of the weekdays.
  static func allWeekdays(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "All Weekdays", locale: locale, bundle: #bundle,
        comment: "The name of the row of the share of days with a play of each month."))
  }

  /// The name of a weekday, as "Sat".
  static func shortWeekdayName(_ weekday: Int, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return calendar.shortStandaloneWeekdaySymbols[weekday - 1]
  }

  /// "Saturday, March", the name of a cell of the grid.
  static func cellName(weekday: Int, month: Int, locale: Locale = .current) -> String {
    let weekday = name(of: .weekday(weekday), locale: locale)
    let month = name(of: .month(month), locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(weekday), \(month)", locale: locale, bundle: #bundle,
        comment:
          "The name of a cell of the grid of weekdays and months. The variables are a weekday and a month."
      ))
  }

  /// The share of the days of a cell, a weekday or a month with a play, as "40%".
  static func share(_ share: Double, locale: Locale = .current) -> String {
    share > 0
      ? share.formatted(RoughPercentFormatStyle(locale: locale))
      : 0.formatted(
        .percent.locale(locale))
  }

  /// What the grid says under it.
  static func gridNote(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Each cell is the share of its days with a play. A cell has only a few days, about 4 in each year, so one dark cell can be chance; the weekdays and the months above say which are clearly different.",
        locale: locale, bundle: #bundle, comment: "A note under the grid of weekdays and months."))
  }

  /// The weekday and month cells added up for a weekday (`month` nil) or a month (`weekday`
  /// nil).
  static func total(of likelihood: DayLikelihood, weekday: Int? = nil, month: Int? = nil)
    -> DayGridCell
  {
    let cells = likelihood.grid.filter {
      (weekday == nil || $0.weekday == weekday) && (month == nil || $0.month == month)
    }
    return DayGridCell(
      weekday: weekday ?? 0, month: month ?? 0, days: cells.reduce(0) { $0 + $1.days },
      played: cells.reduce(0) { $0 + $1.played })
  }

  /// Why there are no factors, or nil when there are.
  static func unavailable(_ likelihood: DayLikelihood, locale: Locale = .current) -> String? {
    guard likelihood.window != nil else { return DayChanceWording.noDays(locale: locale) }
    if likelihood.days < ListeningHistory.dayLikelihoodMinimumDays {
      let days = likelihood.days.formatted(.days.locale(locale))
      let fewest = ListeningHistory.dayLikelihoodMinimumDays.formatted(.days.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Only \(days) can be counted, and this needs \(fewest).", locale: locale,
          bundle: #bundle,
          comment:
            "Why there is nothing to show. The variables are numbers of days, such as 30 days and 56 days."
        ))
    }
    if likelihood.played == 0 {
      return String(
        localized: LocalizedStringResource(
          "None of these days has a play.", locale: locale, bundle: #bundle,
          comment: "Why there is nothing to show: the artist or album was not played."))
    }
    if likelihood.played == likelihood.days {
      return String(
        localized: LocalizedStringResource(
          "Every one of these days has a play.", locale: locale, bundle: #bundle,
          comment: "Why there is nothing to show: the artist or album was played every day."))
    }
    return likelihood.isFitted
      ? nil
      : String(
        localized: LocalizedStringResource(
          "The days could not be fitted.", locale: locale, bundle: #bundle,
          comment: "Why there is nothing to show: the fit failed."))
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for likelihood: DayLikelihood, locale: Locale = .current) -> [String] {
    let level = ChangesWording.timesIn100(likelihood.level)
    let lookBack = ListeningHistory.dayLookBack.formatted(.days.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Each is against a usual day of these days, with the rest of the day as it was, so the weekday, the month and the days before are each taken apart from the others.",
          locale: locale, bundle: #bundle, comment: "A note under how likely kinds of day are.")),
      String(
        localized: LocalizedStringResource(
          "Each range holds the real ratio \(level) times in 100. One with 1× in it is not clearly different from a usual day.",
          locale: locale, bundle: #bundle,
          comment: "A note under how likely kinds of day are. The variable is a number, such as 99."
        )),
      String(
        localized: LocalizedStringResource(
          "Each day counted has the \(lookBack) before it, so the first \(lookBack) with times are not counted.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under how likely kinds of day are. The variable is a number of days, such as 28 days."
        )),
    ]
    if likelihood.months.isEmpty {
      let days = ListeningHistory.dayLikelihoodMonthDays.formatted(.days.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "The months need \(days), so that a month is a season and not one stretch of weeks.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under how likely kinds of day are. The variable is a number of days, such as 1,095 days."
          )))
    }
    return notes
  }
}

/// The lists of the factors, in the order they are shown.
enum DayLikelihoodSection: CaseIterable {
  case weekdays, months, lately

  func factors(of likelihood: DayLikelihood, firstWeekday: Int) -> [FactorLikelihood] {
    switch self {
    case .weekdays:
      // In the order of the locale's week.
      likelihood.weekdays.sorted {
        order(of: $0.factor, firstWeekday: firstWeekday)
          < order(of: $1.factor, firstWeekday: firstWeekday)
      }
    case .months: likelihood.months
    case .lately: likelihood.lately
    }
  }

  private func order(of factor: DayFactor, firstWeekday: Int) -> Int {
    guard case .weekday(let weekday) = factor else { return 0 }
    return (weekday - firstWeekday + 7) % 7
  }

  /// The weekdays, 1 for Sunday to 7 for Saturday, in the order of a week that starts on
  /// `firstWeekday`.
  static func weekdays(firstWeekday: Int) -> [Int] {
    (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 }
  }
}

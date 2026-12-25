//
//  NextMonthWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// What the Next Month report says (RFC 0008, "Next month"), for the rows, VoiceOver and the
/// Markdown alike. Each is in `locale`, which a view gives from its environment and the Markdown
/// from its own.
enum NextMonthWording {
  private static let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(
    .fractionLength(0))

  /// A chance, as "62%".
  static func chance(_ chance: Double, locale: Locale = .current) -> String {
    chance.formatted(percent.locale(locale))
  }

  /// "Albums likely to be played in Dec 2026", or the same of artists.
  static func title(of chances: MonthChances, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let start = chances.month else {
      return ChangesWording.name(of: chances.subject, locale: locale)
    }
    let month = LevelsWording.month(start, timeZone: timeZone, locale: locale)
    return chances.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Albums likely to be played in \(month)", locale: locale, bundle: #bundle,
          comment:
            "The title of the chance that each album is played in a month. The variable is a month, such as Dec 2026."
        ))
      : String(
        localized: LocalizedStringResource(
          "Artists likely to be played in \(month)", locale: locale, bundle: #bundle,
          comment:
            "The title of the chance that each artist is played in a month. The variable is a month, such as Dec 2026."
        ))
  }

  /// How the chances did on the months before: "Tested month by month over 100 months of history, these chances
  /// scored 10% better than the best simple guess.", or that they did no better.
  static func score(of chances: MonthChances, locale: Locale = .current) -> String? {
    guard let score = chances.score else { return nil }
    let months = score.months.formatted(.months.locale(locale))
    guard score.wins else {
      return String(
        localized: LocalizedStringResource(
          "Tested month by month over \(months) of history, these chances did no better than a simple guess, so they are not shown.",
          locale: locale, bundle: #bundle,
          comment:
            "Why the chances of a play in a month are not shown. The variable is a number of months, such as 100 months."
        ))
    }
    let better = score.skill.formatted(percent.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Tested month by month over \(months) of history, these chances scored \(better) better than the best simple guess.",
        locale: locale, bundle: #bundle,
        comment:
          "How the chances of a play in a month did on the months before. The first variable is a number of months, such as 100 months; the second a percentage."
      ))
  }

  /// "Played in 9 of the last 12 months, the last in Nov 2026."
  static func detail(of item: MonthChanceItem, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let year = ListeningHistory.monthChanceYear.formatted(.months.locale(locale))
    let played = item.monthsPlayed.formatted(.number.locale(locale))
    let last = LevelsWording.month(item.lastMonth, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Played in \(played) of the last \(year), the last in \(last).", locale: locale,
        bundle: #bundle,
        comment:
          "How often an artist or album was played in the months before a month. The first variable is a number; the second a number of months, such as 12 months; the third a month, such as Nov 2026."
      ))
  }

  /// What VoiceOver reads for an item: its chance and how often it was played.
  static func accessibilityValue(
    for item: MonthChanceItem, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let chance = chance(item.chance, locale: locale)
    let detail = detail(of: item, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(chance) chance. \(detail)", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the chance that an artist or album is played in a month. The first variable is a percentage; the second how often it was played, such as Played in 9 of the last 12 months, the last in Nov 2026."
      ))
  }

  /// The heading of the table of how often the chances tested came true.
  static func bandsHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "How often earlier chances came true", locale: locale, bundle: #bundle,
        comment:
          "The heading of the table of how often the chances given to earlier months came true."))
  }

  /// A band of chances: "Under 10%", "10% to 25%" or "50% or more".
  static func name(of band: MonthChanceBand, locale: Locale = .current) -> String {
    let lower = chance(band.lower, locale: locale)
    let upper = chance(band.upper, locale: locale)
    if band.lower == 0 {
      return String(
        localized: LocalizedStringResource(
          "Under \(upper)", locale: locale, bundle: #bundle,
          comment: "The lowest band of chances. The variable is a percentage, such as 10%."))
    }
    if band.upper >= 1 {
      return String(
        localized: LocalizedStringResource(
          "\(lower) or more", locale: locale, bundle: #bundle,
          comment: "The highest band of chances. The variable is a percentage, such as 50%."))
    }
    return String(
      localized: LocalizedStringResource(
        "\(lower) to \(upper)", locale: locale, bundle: #bundle,
        comment: "A band of chances. The variables are percentages, such as 10% and 25%."))
  }

  /// "Averaged 60%, and 50% were played."
  static func result(of band: MonthChanceBand, locale: Locale = .current) -> String {
    let mean = chance(band.meanChance, locale: locale)
    let played = chance(band.played, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Averaged \(mean), and \(played) were played.", locale: locale, bundle: #bundle,
        comment:
          "How often the chances of a band came true on earlier months. The first variable is the mean chance, a percentage; the second the share of them that were played, a percentage."
      ))
  }

  /// Why there are no chances.
  static func unavailable(for chances: MonthChances, locale: Locale = .current) -> String {
    let recent = ListeningHistory.monthChanceRecentMonths.formatted(.months.locale(locale))
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    guard chances.month != nil else {
      return String(
        localized: LocalizedStringResource(
          "Chances need snapshots no more than \(gap) apart in each of the \(recent) before the month.",
          locale: locale, bundle: #bundle,
          comment:
            "Why the chances of a play in a month cannot be shown. The first variable is a number of days, such as 35 days; the second a number of months, such as 3 months."
        ))
    }
    if chances.score == nil {
      let months = (2 * ListeningHistory.monthChanceTestMonths).formatted(.months.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Chances need at least \(months), each with snapshots no more than \(gap) apart in it and in the \(recent) before it, to be tested.",
          locale: locale, bundle: #bundle,
          comment:
            "Why the chances of a play in a month cannot be shown. The first variable is a number of months, such as 24 months; the second a number of days, such as 35 days; the third a number of months, such as 3 months."
        ))
    }
    if !chances.wins {
      return score(of: chances, locale: locale) ?? ""
    }
    let year = ListeningHistory.monthChanceYear.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Nothing has a dated play in the last \(year).", locale: locale, bundle: #bundle,
        comment:
          "Why there are no chances of a play in a month. The variable is a number of months, such as 12 months."
      ))
  }

  /// How the chances are found and tested.
  static func notes(for chances: MonthChances, locale: Locale = .current) -> [String] {
    let year = ListeningHistory.monthChanceYear.formatted(.months.locale(locale))
    let refit = ListeningHistory.monthChanceRefitMonths.formatted(.months.locale(locale))
    return [
      String(
        localized: LocalizedStringResource(
          "A chance is of a dated play in the month, from the plays of the whole months before it. Each artist or album with a dated play in the last \(year) has one, and the plays in the month itself are not counted.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chances of a play in a month. The variable is a number of months, such as 12 months."
        )),
      String(
        localized: LocalizedStringResource(
          "Each earlier month was given the chances that the months before it would have given, fitted again every \(refit), and scored by the Brier score against simple guesses: the share of all of them that were played, that share for those played the month before and for those not, and the share of each one's last \(year) with a play.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chances of a play in a month. Both variables are a number of months, such as 12 months. The Brier score is the mean of the square of the chance minus 1 or 0."
        )),
    ]
  }
}

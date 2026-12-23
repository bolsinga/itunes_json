//
//  DayChanceWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// What the Chance report says (RFC 0008, Step 4), for the rows, VoiceOver and the Markdown alike.
/// Each is in `locale`, which a view gives from its environment and the Markdown from its own.
enum DayChanceWording {
  /// "Artists, Dec 20, 2025 – Dec 19, 2026".
  static func title(of chances: DayChances, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = chances.window else {
      return ChangesWording.name(of: chances.subject, locale: locale)
    }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return chances.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Albums, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of the chance of a day with each album. The variable is a range of days."
        ))
      : String(
        localized: LocalizedStringResource(
          "Artists, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of the chance of a day with each artist. The variable is a range of days."))
  }

  /// "About 1 day in 4", or "About 62% of days" for a chance of a half or more.
  static func chance(of item: ItemDayChance, locale: Locale = .current) -> String {
    let inverse = (1 / item.chance).rounded()
    guard item.chance < 0.5, inverse.isFinite else {
      let percent = item.chance.formatted(.percent.precision(.fractionLength(0)).locale(locale))
      return String(
        localized: LocalizedStringResource(
          "About \(percent) of days", locale: locale, bundle: #bundle,
          comment:
            "The chance of a day with a play of an artist or album. The variable is a percentage."
        ))
    }
    let days = Int(inverse)
    return String(
      localized: LocalizedStringResource(
        "About 1 day in \(days)", locale: locale, bundle: #bundle,
        comment:
          "The chance of a day with a play of an artist or album, such as 1 day in 4. The variable is a number of days."
      ))
  }

  /// "95% range 22% to 28%".
  static func range(of item: ItemDayChance, level: Double, locale: Locale = .current) -> String {
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let percent = RoughPercentFormatStyle(locale: locale)
    let lower = item.range.lowerBound.formatted(percent)
    let upper = item.range.upperBound.formatted(percent)
    return String(
      localized: LocalizedStringResource(
        "\(level) range \(lower) to \(upper)", locale: locale, bundle: #bundle,
        comment:
          "The range of the chance of a day. The variables are the level (95%) and the ends of the range (22%, 28%)."
      ))
  }

  /// "On 120 of 365 days".
  static func days(of item: ItemDayChance, in chances: DayChances, locale: Locale = .current)
    -> String
  {
    let played = item.days.formatted(.number.locale(locale))
    let all = chances.days.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "On \(played) of \(all)", locale: locale, bundle: #bundle,
        comment:
          "The days with a play of an artist or album. The first variable is a number; the second is a number of days, such as 365 days."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for item: ItemDayChance, in chances: DayChances, locale: Locale = .current
  ) -> String {
    let chance = chance(of: item, locale: locale)
    let range = range(of: item, level: chances.level, locale: locale)
    let days = days(of: item, in: chances, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(chance), \(range). \(days).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the chance of a day. The variables are the chance, its range and its days."
      ))
  }

  /// Why there are no chances, when no day has plays with times.
  static func noDays(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "No plays have their days: in the history that is shown, the snapshots are too far apart and too many of the plays between them have no time.",
        locale: locale, bundle: #bundle, comment: "Why the chances are empty."))
  }

  /// Why there are no chances, when too few days have plays with times.
  static func tooFewDays(_ days: Int, locale: Locale = .current) -> String {
    let days = days.formatted(.days.locale(locale))
    let fewest = ListeningHistory.dayChanceMinimumDays.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Only \(days) have plays with times, and a chance needs \(fewest).", locale: locale,
        bundle: #bundle,
        comment:
          "Why the chances are empty. The variables are numbers of days, such as 12 days and 28 days."
      ))
  }

  /// The notes under the list, in the order they are shown.
  static func notes(for chances: DayChances, locale: Locale = .current) -> [String] {
    let gap = ListeningHistory.daySnapshotGap.formatted(.days.locale(locale))
    let hidden = ListeningHistory.daySnapshotGapUndatedShare.formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    let level = ChangesWording.timesIn100(chances.level)
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Only days whose plays have times are counted: from the last time the snapshots were more than \(gap) apart and more than \(hidden) of the plays between them had no time, through the last snapshot. Today is not over, so it is not counted.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chances. The first variable is a number of days, such as 7 days; the second a percentage of the plays."
        )),
      String(
        localized: LocalizedStringResource(
          "Each range holds the real chance \(level) times in 100.", locale: locale,
          bundle: #bundle,
          comment: "A note under the chances. The variable is a number, such as 95."
        )),
      String(
        localized: LocalizedStringResource(
          "Listening comes in runs, so the ranges are widened by how much the weeks vary.",
          locale: locale, bundle: #bundle, comment: "A note under the chances.")),
    ]
    if chances.undatedShare >= 0.005 {
      let share = chances.undatedShare.formatted(
        .percent.precision(.fractionLength(0)).locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out: \(share) of the plays of these days, which have no time.", locale: locale,
            bundle: #bundle,
            comment: "A note under the chances. The variable is a percentage of the plays.")))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}

//
//  LevelsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import iTunesArchive

/// The words of the levels of the plays a month (RFC 0008, "Change points"), for the window and
/// the Markdown.
enum LevelsWording {
  /// The month, as "Mar 2022", in the zone of the policy.
  static func month(_ start: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
    start.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  /// The months of a level, as "Mar 2022 – Nov 2026".
  static func range(of level: ListeningLevel, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    // The end is the start of the month after the last, so a day before it is in the last.
    let last = max(level.start, level.end.addingTimeInterval(-86_400))
    return (level.start..<last).formatted(
      Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  static func title(of levels: ListeningLevels, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let first = levels.months.first, let last = levels.months.last else {
      return String(
        localized: LocalizedStringResource(
          "Levels", locale: locale, bundle: #bundle,
          comment: "The title of the levels that the plays a month fall into."))
    }
    let months = (first.start..<max(first.start, last.start)).formatted(
      Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
    return String(
      localized: LocalizedStringResource(
        "Levels, \(months)", locale: locale, bundle: #bundle,
        comment:
          "The title of the levels that the plays a month fall into. The variable is a range of months, such as Feb 2015 – Nov 2026."
      ))
  }

  /// "About 900 plays a month".
  static func perMonth(_ level: ListeningLevel, locale: Locale = .current) -> String {
    let plays = Int(level.perMonth.rounded()).formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "About \(plays) a month", locale: locale, bundle: #bundle,
        comment:
          "The plays a month of a level. The variable is a number of plays, such as 900 plays."
      ))
  }

  /// "Up 41% from the level before" or "Down 53% from the level before", or nil for the first
  /// level of a run.
  static func change(of level: ListeningLevel, locale: Locale = .current) -> String? {
    guard let change = level.change else { return nil }
    let percent = abs(change - 1).formatted(.percent.precision(.fractionLength(0)).locale(locale))
    return change >= 1
      ? String(
        localized: LocalizedStringResource(
          "Up \(percent) from the level before", locale: locale, bundle: #bundle,
          comment: "How much a level of the plays a month rose. The variable is a percentage."))
      : String(
        localized: LocalizedStringResource(
          "Down \(percent) from the level before", locale: locale, bundle: #bundle,
          comment: "How much a level of the plays a month fell. The variable is a percentage."))
  }

  /// The newest change, as "From Mar 2022, about 900 plays a month, up 41% from the level
  /// before.", or that there is none.
  static func headline(of levels: ListeningLevels, timeZone: TimeZone, locale: Locale = .current)
    -> String?
  {
    guard !levels.levels.isEmpty else { return nil }
    guard let latest = levels.changes.last, let change = latest.change else {
      return String(
        localized: LocalizedStringResource(
          "No change in level: the plays a month stay about the same.", locale: locale,
          bundle: #bundle,
          comment: "Over the chart of the levels of the plays a month, when no level changes."))
    }
    let start = month(latest.start, timeZone: timeZone, locale: locale)
    let plays = Int(latest.perMonth.rounded()).formatted(.plays.locale(locale))
    let percent = abs(change - 1).formatted(.percent.precision(.fractionLength(0)).locale(locale))
    return change >= 1
      ? String(
        localized: LocalizedStringResource(
          "The latest change: from \(start), about \(plays) a month, up \(percent) from the level before.",
          locale: locale, bundle: #bundle,
          comment:
            "The newest rise of the plays a month. The first variable is a month, such as Mar 2022; the second a number of plays, such as 900 plays; the third a percentage."
        ))
      : String(
        localized: LocalizedStringResource(
          "The latest change: from \(start), about \(plays) a month, down \(percent) from the level before.",
          locale: locale, bundle: #bundle,
          comment:
            "The newest fall of the plays a month. The first variable is a month, such as Mar 2022; the second a number of plays, such as 900 plays; the third a percentage."
        ))
  }

  /// What VoiceOver reads for a level: its months, its plays a month and its change.
  static func accessibilityValue(
    of level: ListeningLevel, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let range = range(of: level, timeZone: timeZone, locale: locale)
    let perMonth = perMonth(level, locale: locale)
    guard let change = change(of: level, locale: locale) else {
      return String(
        localized: LocalizedStringResource(
          "\(range): \(perMonth)", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a level of the plays a month. The first variable is a range of months; the second the plays a month, such as About 900 plays a month."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "\(range): \(perMonth), \(change)", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a level of the plays a month. The first variable is a range of months; the second the plays a month, such as About 900 plays a month; the third its change, such as Up 41% from the level before."
      ))
  }

  /// How the levels are found, and what they are of.
  static func notes(locale: Locale = .current) -> [String] {
    let months = ListeningHistory.levelMonths.formatted(.months.locale(locale))
    let run = ListeningHistory.levelRunMonths.formatted(.months.locale(locale))
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    return [
      String(
        localized: LocalizedStringResource(
          "A level is at least \(months) whose plays a month stay about the same. A change is a move to a new level that is larger than the swings from month to month explain.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chart of the levels of the plays a month. The variable is a number of months, such as 6 months."
        )),
      String(
        localized: LocalizedStringResource(
          "Only runs of at least \(run) with snapshots no more than \(gap) apart have levels. The lighter bars are months whose snapshots are further apart, which are the estimate.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chart of the levels of the plays a month. The first variable is a number of months, such as 24 months; the second a number of days, such as 35 days."
        )),
      String(
        localized: LocalizedStringResource(
          "The plays with no time are estimated.", locale: locale, bundle: #bundle,
          comment: "A note under the chart of the levels of the plays a month.")),
    ]
  }

  /// Why there are no levels.
  static func unavailable(locale: Locale = .current) -> String {
    let run = ListeningHistory.levelRunMonths.formatted(.months.locale(locale))
    let gap = ListeningHistory.yearEarlierSnapshotGap.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Levels need at least \(run) in a row with snapshots no more than \(gap) apart.",
        locale: locale, bundle: #bundle,
        comment:
          "Why the levels of the plays a month cannot be shown. The first variable is a number of months, such as 24 months; the second a number of days, such as 35 days."
      ))
  }
}

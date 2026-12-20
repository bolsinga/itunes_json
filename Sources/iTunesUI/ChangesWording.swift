//
//  ChangesWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation
import iTunesArchive

/// What the Changes report says, in plain words, for the rows, VoiceOver and the Markdown alike, so
/// that they say the same thing. Each is in `locale`, which a view gives from its environment and
/// the Markdown from its own.
enum ChangesWording {
  /// From this share of estimated plays, a note says how many there are.
  static let noteShare = 0.05
  /// From this share, a warning at the top says that the changes are less sure.
  static let warningShare = 0.25

  /// A level as a whole number of times in 100, as 99.
  static func timesIn100(_ level: Double) -> Int { Int((level * 100).rounded()) }

  /// "12 → 31".
  static func beforeAndLately(_ change: ItemChange, locale: Locale = .current) -> String {
    let before = change.before.formatted(.approximate.locale(locale))
    let lately = change.lately.formatted(.approximate.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(before) → \(lately)", locale: locale, bundle: #bundle,
        comment: "The plays of an artist or album before and lately. The variables are numbers."))
  }

  /// The change in words, with its range, as "At least 1.4× as much, likely about 2.1× (99% range
  /// 1.4× to 3.5×)".
  static func words(for change: ItemChange, level: Double, locale: Locale = .current) -> String {
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    if change.range.lowerBound > 1 {
      let times = RatioFormatStyle(locale: locale)
      let lower = change.range.lowerBound.formatted(times)
      let ratio = change.ratio.formatted(times)
      guard change.range.upperBound.isFinite else {
        return String(
          localized: LocalizedStringResource(
            "At least \(lower) as much, likely about \(ratio) (\(level) range \(lower) and up)",
            locale: locale, bundle: #bundle,
            comment:
              "A change with no upper end. The variables are the lower end (1.4×), the likely change (2.1×), the level (99%) and the lower end again."
          ))
      }
      let upper = change.range.upperBound.formatted(times)
      return String(
        localized: LocalizedStringResource(
          "At least \(lower) as much, likely about \(ratio) (\(level) range \(lower) to \(upper))",
          locale: locale, bundle: #bundle,
          comment:
            "A change up. The variables are the lower end (1.4×), the likely change (2.1×), the level (99%), and the range (1.4×, 3.5×)."
        ))
    }
    let percent = RoughPercentFormatStyle(locale: locale)
    let lower = change.range.lowerBound.formatted(percent)
    let upper = change.range.upperBound.formatted(percent)
    let ratio = change.ratio.formatted(percent)
    return String(
      localized: LocalizedStringResource(
        "At most \(upper) as much, likely about \(ratio) (\(level) range \(lower) to \(upper))",
        locale: locale, bundle: #bundle,
        comment:
          "A change down. The variables are the upper end (40%), the likely share (25%), the level (99%), and the range (10%, 40%)."
      ))
  }

  /// What VoiceOver reads for a row: the words and the plays.
  static func accessibilityValue(for change: ItemChange, level: Double, locale: Locale = .current)
    -> String
  {
    let words = words(for: change, level: level, locale: locale)
    let before = change.before.formatted(.approximate.locale(locale))
    let lately = change.lately.formatted(.approximate.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(words). \(before) plays before, \(lately) lately.", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a change. The first variable is the change in words; the others are numbers of plays."
      ))
  }

  /// "Artists" or "Albums".
  static func name(of subject: RankingSubject, locale: Locale = .current) -> String {
    subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle, comment: "A choice to show albums."))
      : String(
        localized: LocalizedStringResource(
          "Artists", locale: locale, bundle: #bundle, comment: "A choice to show artists."))
  }

  /// The days of a window, as "Sep 20 – Dec 18, 2026".
  static func days(of window: DateInterval, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    window.formatted(DayRangeFormatStyle(timeZone: timeZone, locale: locale))
  }

  /// "Artists, Sep 20 – Dec 18, 2026, against Jun 22 – Sep 19, 2026".
  static func title(of changes: RisingAndFalling, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let lately = days(of: changes.lately, timeZone: timeZone, locale: locale)
    let before = days(of: changes.before, timeZone: timeZone, locale: locale)
    return changes.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Albums, \(lately), against \(before)", locale: locale, bundle: #bundle,
          comment:
            "The title of the changes of albums. The variables are ranges of days, lately and before."
        ))
      : String(
        localized: LocalizedStringResource(
          "Artists, \(lately), against \(before)", locale: locale, bundle: #bundle,
          comment:
            "The title of the changes of artists. The variables are ranges of days, lately and before."
        ))
  }

  /// The share of the plays that are estimated, as "12%".
  static func estimatedShare(of share: Double, locale: Locale = .current) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// A warning when so many plays are estimated that the changes are less sure, or nil.
  static func warning(for changes: RisingAndFalling, locale: Locale = .current) -> String? {
    guard changes.estimatedShare > warningShare else { return nil }
    let share = estimatedShare(of: changes.estimatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of these plays have no time and are estimated, because the snapshots are far apart, so these changes are less sure.",
        locale: locale, bundle: #bundle,
        comment: "A warning over the changes. The variable is a percentage of the plays."))
  }

  /// "Played More" or "Played Less", the headings of the lists.
  static func heading(rising: Bool, locale: Locale = .current) -> String {
    rising
      ? String(
        localized: LocalizedStringResource(
          "Played More", locale: locale, bundle: #bundle,
          comment: "The heading of the artists or albums played clearly more lately."))
      : String(
        localized: LocalizedStringResource(
          "Played Less", locale: locale, bundle: #bundle,
          comment: "The heading of the artists or albums played clearly less lately."))
  }

  /// What a list says when nothing is in it.
  static func nothing(rising: Bool, locale: Locale = .current) -> String {
    rising
      ? String(
        localized: LocalizedStringResource(
          "Nothing was clearly played more.", locale: locale, bundle: #bundle,
          comment: "What the list of things played more says when it is empty."))
      : String(
        localized: LocalizedStringResource(
          "Nothing was clearly played less.", locale: locale, bundle: #bundle,
          comment: "What the list of things played less says when it is empty."))
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, rising: Bool, locale: Locale = .current) -> String? {
    guard count > 0 else { return nil }
    return rising
      ? String(
        localized: LocalizedStringResource(
          "…and \(count) more were clearly played more.", locale: locale, bundle: #bundle,
          comment: "Under a list cut short. The variable is how many more were played more."))
      : String(
        localized: LocalizedStringResource(
          "…and \(count) more were clearly played less.", locale: locale, bundle: #bundle,
          comment: "Under a list cut short. The variable is how many more were played less."))
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for changes: RisingAndFalling, locale: Locale = .current) -> [String] {
    let level = timesIn100(changes.level)
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Plays are compared as a share of all your listening, so playing more music overall does not make everything rise.",
          locale: locale, bundle: #bundle, comment: "A note under the changes.")),
      String(
        localized: LocalizedStringResource(
          "Something with few plays counts as typical until it has more.", locale: locale,
          bundle: #bundle, comment: "A note under the changes.")),
    ]
    if changes.unsureRising > 0 || changes.unsureFalling > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(changes.unsureRising) more were played more, and \(changes.unsureFalling) less, but with too few plays to be sure.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the changes. The variables are how many more were played more and less."
          )))
    }
    notes.append(
      changes.subject == .album
        ? String(
          localized: LocalizedStringResource(
            "Each range holds the real change \(level) times in 100, so with hundreds of albums a few may be listed by chance.",
            locale: locale, bundle: #bundle,
            comment: "A note under the changes of albums. The variable is a number, such as 99."))
        : String(
          localized: LocalizedStringResource(
            "Each range holds the real change \(level) times in 100, so with hundreds of artists a few may be listed by chance.",
            locale: locale, bundle: #bundle,
            comment: "A note under the changes of artists. The variable is a number, such as 99.")))
    notes.append(
      String(
        localized: LocalizedStringResource(
          "Plays come in runs, such as an album played through, so the ranges are as wide as the runs make them.",
          locale: locale, bundle: #bundle, comment: "A note under the changes.")))
    if changes.estimatedShare >= noteShare && changes.estimatedShare <= warningShare {
      let share = estimatedShare(of: changes.estimatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of these plays have no time and are estimated from the snapshots.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the changes or the drift. The variable is a percentage of the plays."
          )))
    }
    return notes
  }
}

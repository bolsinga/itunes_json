//
//  DayEndsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// What the First and Last report says (RFC 0008, Step 6), for the rows, VoiceOver and the
/// Markdown alike. Each is in `locale`, which a view gives from its environment and the Markdown
/// from its own.
enum DayEndsWording {
  /// The name of a kind, for the picker and the headings.
  static func name(of kind: DayEnds.Kind) -> LocalizedStringResource {
    switch kind {
    case .first:
      LocalizedStringResource(
        "First", bundle: #bundle,
        comment: "The name of the list of the artists or albums that start a day.")
    case .last:
      LocalizedStringResource(
        "Last", bundle: #bundle,
        comment: "The name of the list of the artists or albums that end a day.")
    }
  }

  /// What the items of a kind are, a sentence over its list.
  static func about(_ kind: DayEnds.Kind, subject: RankingSubject, locale: Locale = .current)
    -> String
  {
    switch (kind, subject) {
    case (.first, .album):
      String(
        localized: LocalizedStringResource(
          "The albums that start a day more often than chance.", locale: locale, bundle: #bundle,
          comment: "Over the list of the albums played first on a day."))
    case (.last, .album):
      String(
        localized: LocalizedStringResource(
          "The albums that end a day more often than chance.", locale: locale, bundle: #bundle,
          comment: "Over the list of the albums played last on a day."))
    case (.first, _):
      String(
        localized: LocalizedStringResource(
          "The artists that start a day more often than chance.", locale: locale,
          bundle: #bundle, comment: "Over the list of the artists played first on a day."))
    case (.last, _):
      String(
        localized: LocalizedStringResource(
          "The artists that end a day more often than chance.", locale: locale, bundle: #bundle,
          comment: "Over the list of the artists played last on a day."))
    }
  }

  /// "Albums that start and end the day, Jan 2 – Mar 31, 2022", or the same of artists.
  static func title(of ends: DayEnds, timeZone: TimeZone, locale: Locale = .current) -> String {
    guard let window = ends.window else {
      return ChangesWording.name(of: ends.subject, locale: locale)
    }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return ends.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Albums that start and end the day, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of the albums played first and last on a day. The variable is a range of days."
        ))
      : String(
        localized: LocalizedStringResource(
          "Artists that start and end the day, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of the artists played first and last on a day. The variable is a range of days."
        ))
  }

  /// A time after midnight as a time of day, such as "9:14 AM". A time past the next midnight is
  /// the time on the next day.
  static func time(_ seconds: TimeInterval, locale: Locale = .current) -> String {
    Date(timeIntervalSinceReferenceDate: seconds.rounded()).formatted(
      Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt))
  }

  /// The sentences over the list: the days with music, when they start and end, and the days
  /// picked up from the day before.
  static func summaries(of ends: DayEnds, locale: Locale = .current) -> [String] {
    guard ends.daysPlayed > 0 else { return [] }
    let played = ends.daysPlayed.formatted(.number.locale(locale))
    let days = ends.days.formatted(.days.locale(locale))
    var lines = [
      String(
        localized: LocalizedStringResource(
          "\(played) of \(days) had music.", locale: locale, bundle: #bundle,
          comment:
            "How many days had a song played. The first variable is a number; the second a number of days, such as 365 days."
        ))
    ]
    if let firstStart = ends.firstStart, let lastEnd = ends.lastEnd {
      let first = time(firstStart, locale: locale)
      let last = time(lastEnd, locale: locale)
      lines.append(
        String(
          localized: LocalizedStringResource(
            "Typically the first song of a day started at \(first), and the last ended at \(last).",
            locale: locale, bundle: #bundle,
            comment:
              "The median times of the start of the first song of a day and of the end of the last. The variables are times of day, such as 9:14 AM."
          )))
    }
    if ends.pickedUp > 0 {
      let picked = ends.pickedUp.formatted(.days.locale(locale))
      lines.append(
        ends.subject == .album
          ? String(
            localized: LocalizedStringResource(
              "\(picked) started with the album that ended the day before.", locale: locale,
              bundle: #bundle,
              comment:
                "How many days started with the album played last the day before. The variable is a number of days, such as 12 days."
            ))
          : String(
            localized: LocalizedStringResource(
              "\(picked) started with the artist that ended the day before.", locale: locale,
              bundle: #bundle,
              comment:
                "How many days started with the artist played last the day before. The variable is a number of days, such as 12 days."
            )))
    }
    return lines
  }

  /// The main words of a row: "First on 14 days".
  static func headline(of item: DayEndItem, kind: DayEnds.Kind, locale: Locale = .current)
    -> String
  {
    let days = item.days(kind).formatted(.days.locale(locale))
    switch kind {
    case .first:
      return String(
        localized: LocalizedStringResource(
          "First on \(days)", locale: locale, bundle: #bundle,
          comment:
            "How many days an artist or album was played first. The variable is a number of days, such as 14 days."
        ))
    case .last:
      return String(
        localized: LocalizedStringResource(
          "Last on \(days)", locale: locale, bundle: #bundle,
          comment:
            "How many days an artist or album was played last. The variable is a number of days, such as 14 days."
        ))
    }
  }

  /// How it compares with chance: "3.2 times as often as chance".
  static func detail(of item: DayEndItem, kind: DayEnds.Kind, locale: Locale = .current)
    -> String
  {
    let lift = item.lift(kind).formatted(.number.precision(.fractionLength(1)).locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(lift) times as often as chance", locale: locale, bundle: #bundle,
        comment:
          "How much more often an artist or album was played first, or last, on a day than chance would have it. The variable is a number with a decimal, such as 3.2."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for item: DayEndItem, kind: DayEnds.Kind, locale: Locale = .current
  ) -> String {
    let headline = headline(of: item, kind: kind, locale: locale)
    let detail = detail(of: item, kind: kind, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(headline), \(detail).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for an artist or album played first or last on a day. The first variable is how many days, such as First on 14 days; the second how that compares with chance."
      ))
  }

  /// Under a table cut short: "…and 3 more albums.", or of artists, or nil with none.
  static func more(_ count: Int, subject: RankingSubject, locale: Locale = .current) -> String? {
    guard count > 0 else { return nil }
    return subject == .album
      ? FadingWording.more(count, locale: locale)
      : String(
        localized: LocalizedStringResource(
          "…and \(count) more artists.", locale: locale, bundle: #bundle,
          comment: "Under a list of artists cut short. The variable is how many more there are."))
  }

  /// Why a day has no ends, when the gaps were not split into sessions.
  static func noSessions(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "The first and last of a day need sessions, and the gaps between songs do not split into them. See Sessions.",
        locale: locale, bundle: #bundle,
        comment:
          "Why the artists or albums played first and last on a day are empty. Sessions is the name of a report."
      ))
  }

  /// Why a list is empty.
  static func noItems(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.dayEndMinimumDays.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "None was here on at least \(fewest) and more often than chance.", locale: locale,
        bundle: #bundle,
        comment:
          "Why a list of the artists or albums played first, or last, on a day is empty. The variable is a number of days, such as 3 days."
      ))
  }

  /// A warning when so many plays have no time that the ends are less sure, or nil.
  static func warning(for ends: DayEnds, locale: Locale = .current) -> String? {
    guard ends.undatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: ends.undatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of the plays of these days have no time, so the first and last songs of many days are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "A warning over the artists or albums played first and last on a day. The variable is a percentage of the plays."
      ))
  }

  /// The notes under the lists, in the order they are shown.
  static func notes(for ends: DayEnds, locale: Locale = .current) -> [String] {
    let fewest = ListeningHistory.dayEndMinimumDays.formatted(.days.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "A day is midnight to midnight, and a session is of the day it starts on, so one that goes on past midnight ends the day before. The first of a day is the first song of its first session, and the last the last song of its last.",
          locale: locale, bundle: #bundle,
          comment: "A note under the artists or albums played first and last on a day.")),
      String(
        localized: LocalizedStringResource(
          "Chance gives each one played on a day the same chance to start it, and to end it.",
          locale: locale, bundle: #bundle,
          comment: "A note under the artists or albums played first and last on a day.")),
      String(
        localized: LocalizedStringResource(
          "One is listed when it is first, or last, on at least \(fewest) and more often than chance, the most above chance first.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the artists or albums played first and last on a day. The variable is a number of days, such as 3 days."
        )),
    ]
    if ends.unsureFirsts > 0 {
      let unsure = ends.unsureFirsts.formatted(.days.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out of the firsts: \(unsure) whose first song has plays with no time, which may have been earlier.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the artists or albums played first on a day. The variable is a number of days, such as 4 days."
          )))
    }
    if ends.undatedShare >= ChangesWording.noteShare
      && ends.undatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: ends.undatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of the plays of these days have no time, so some songs played first or last may be missing.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under the artists or albums played first and last on a day. The variable is a percentage of the plays."
          )))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}

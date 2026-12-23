//
//  SessionsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// What the Sessions report says (RFC 0008, Step 6), for the chart, the tables and the Markdown
/// alike. Each is in `locale`, which a view gives from its environment and the Markdown from its
/// own.
enum SessionsWording {
  /// A length of time, from seconds to days, in at most two units: "3 hr, 12 min" or "45 sec".
  static func length(_ seconds: TimeInterval, locale: Locale = .current) -> String {
    Duration.seconds(seconds.rounded()).formatted(
      .units(
        allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2,
        fractionalPart: .hide(rounded: .toNearestOrEven)
      ).locale(locale))
  }

  /// "Sessions, Jan 2 – Mar 31, 2022", or "Sessions" when there are no days.
  static func title(of sessions: ListeningSessions, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = sessions.window else {
      return String(
        localized: LocalizedStringResource(
          "Sessions", locale: locale, bundle: #bundle,
          comment: "The title of the sessions of songs played one after another, with no days."))
    }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Sessions, \(days)", locale: locale, bundle: #bundle,
        comment:
          "The title of the sessions of songs played one after another. The variable is a range of days."
      ))
  }

  /// Why there are no sessions, when no day has plays with times.
  static func noDays(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "No plays have their times: in the history that is shown, the snapshots are too far apart and too many of the plays between them have no time.",
        locale: locale, bundle: #bundle, comment: "Why the sessions are empty."))
  }

  /// Why there are no sessions, when too few gaps have times.
  static func tooFewGaps(_ gaps: Int, locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "These days have only \(gaps) gaps between songs, too few to find where a session ends.",
        locale: locale, bundle: #bundle,
        comment:
          "Why the sessions are empty. The variable is a number of gaps between one song and the next."
      ))
  }

  /// Why there are no sessions, when the gaps are not short and long.
  static func noGroups(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "The gaps between songs do not split into short ones inside a session and long ones between sessions.",
        locale: locale, bundle: #bundle, comment: "Why the sessions are empty."))
  }

  /// The sentences over the chart: the limit, the typical gaps, the overlap, the sessions and
  /// their median.
  static func summaries(of sessions: ListeningSessions, locale: Locale = .current) -> [String] {
    guard let fit = sessions.fit else { return [] }
    let limit = length(fit.limit, locale: locale)
    let inside = length(fit.typicalInside, locale: locale)
    let between = length(fit.typicalBetween, locale: locale)
    let overlap = fit.overlap.formatted(.percent.precision(.fractionLength(0...1)).locale(locale))
    let played = sessions.daysPlayed.formatted(.number.locale(locale))
    let days = sessions.days.formatted(.days.locale(locale))
    var lines = [
      String(
        localized: LocalizedStringResource(
          "A gap of more than \(limit) between songs ends a session.", locale: locale,
          bundle: #bundle,
          comment:
            "Where a session of songs played one after another ends. The variable is a length of time, such as 25 min."
        )),
      String(
        localized: LocalizedStringResource(
          "Inside a session the typical gap between songs is \(inside), and between sessions it is \(between).",
          locale: locale, bundle: #bundle,
          comment:
            "The typical gaps from the end of one song to the start of the next. The variables are lengths of time, such as 4 sec and 14 hr."
        )),
      String(
        localized: LocalizedStringResource(
          "By the two curves, about \(overlap) of the gaps fall on the wrong side of the limit.",
          locale: locale, bundle: #bundle,
          comment:
            "How sure the limit between sessions is. The variable is a percentage of the gaps between songs."
        )),
      String(
        localized: LocalizedStringResource(
          "\(sessions.sessions) sessions on \(played) of \(days).", locale: locale,
          bundle: #bundle,
          comment:
            "How many sessions of songs there were. The first variable is a number of sessions; the second a number; the third a number of days, such as 89 days."
        )),
    ]
    if let median = sessions.medianLength, let songs = sessions.medianSongs {
      let length = length(median, locale: locale)
      let count = songs.formatted(.songs.locale(locale))
      lines.append(
        String(
          localized: LocalizedStringResource(
            "Half of the sessions last \(length) or less, and half have \(count) or fewer.",
            locale: locale, bundle: #bundle,
            comment:
              "The middle session. The first variable is a length of time, such as 45 min; the second a number of songs, such as 9 songs."
          )))
    }
    return lines
  }

  /// The name of a bar of the table of lengths: "Up to 15 min", or "More than 4 hr".
  static func name(of bin: ListeningSessions.LengthBin, locale: Locale = .current) -> String {
    guard let upTo = bin.upTo else {
      let last = length(ListeningHistory.sessionLengthEnds.last ?? 0, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "More than \(last)", locale: locale, bundle: #bundle,
          comment:
            "The last row of a table of the lengths of sessions. The variable is a length of time, such as 4 hr."
        ))
    }
    let end = length(upTo, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Up to \(end)", locale: locale, bundle: #bundle,
        comment:
          "A row of a table of the lengths of sessions. The variable is a length of time, such as 15 min."
      ))
  }

  /// The share of the sessions in a bar of the table of lengths.
  static func share(
    of bin: ListeningSessions.LengthBin, in sessions: ListeningSessions,
    locale: Locale = .current
  ) -> String {
    let share = sessions.sessions > 0 ? Double(bin.sessions) / Double(sessions.sessions) : 0
    return share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// The headings of the table of lengths.
  static func lengthHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Length", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the lengths of sessions, in a table."))
  }

  static func sessionsHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Sessions", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the number of sessions, in a table."))
  }

  static func shareHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Share", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the share of the sessions, in a table."))
  }

  /// The heading of the list of the longest sessions.
  static func longestHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "The Longest Sessions", locale: locale, bundle: #bundle,
        comment: "The heading of a list of the longest sessions of songs played one after another."
      ))
  }

  /// When a session started: "Mar 5, 2022 at 8:14 PM".
  static func start(of session: ListeningSession, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    session.start.formatted(
      Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone))
  }

  /// What a longest session was: "Mar 5, 2022 at 8:14 PM: 3 hr, 12 min, 48 songs, mostly Artist".
  static func about(_ session: ListeningSession, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let start = start(of: session, timeZone: timeZone, locale: locale)
    let length = length(session.length, locale: locale)
    let songs = session.songs.formatted(.songs.locale(locale))
    guard let artist = session.artist else {
      return String(
        localized: LocalizedStringResource(
          "\(start): \(length), \(songs)", locale: locale, bundle: #bundle,
          comment:
            "A long session. The first variable is when it started, such as Mar 5, 2022 at 8:14 PM; the second a length of time, such as 3 hr, 12 min; the third a number of songs, such as 48 songs."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "\(start): \(length), \(songs), mostly \(artist)", locale: locale, bundle: #bundle,
        comment:
          "A long session. The first variable is when it started, such as Mar 5, 2022 at 8:14 PM; the second a length of time, such as 3 hr, 12 min; the third a number of songs, such as 48 songs; the fourth the artist with the most songs in it."
      ))
  }

  /// A warning when so many plays have no time that the gaps hide plays, or nil.
  static func warning(for sessions: ListeningSessions, locale: Locale = .current) -> String? {
    guard sessions.undatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: sessions.undatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of the plays of these days have no time, so some gaps hide plays and these sessions are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment: "A warning over the sessions. The variable is a percentage of the plays."))
  }

  /// The notes under the report, in the order they are shown.
  static func notes(for sessions: ListeningSessions, locale: Locale = .current) -> [String] {
    let gap = ListeningHistory.daySnapshotGap.formatted(.days.locale(locale))
    let hidden = ListeningHistory.daySnapshotGapUndatedShare.formatted(
      .percent.precision(.fractionLength(0)).locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Only days whose plays have times are counted: from the last time the snapshots were more than \(gap) apart and more than \(hidden) of the plays between them had no time, through the last snapshot. Today is not over, so it is not counted.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the sessions. The first variable is a number of days, such as 7 days; the second a percentage of the plays."
        )),
      String(
        localized: LocalizedStringResource(
          "A gap is the time from the end of a song, its start and its length, to the start of the next. A song skipped early ends after the next starts, and its gap counts as a second.",
          locale: locale, bundle: #bundle, comment: "A note under the sessions.")),
      String(
        localized: LocalizedStringResource(
          "The gaps are on a log scale, where they fall into two humps: short gaps inside a session and long ones between sessions. Two normal curves are fitted to the humps, and the limit is where they cross.",
          locale: locale, bundle: #bundle, comment: "A note under the sessions.")),
    ]
    if sessions.undatedShare >= ChangesWording.noteShare
      && sessions.undatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: sessions.undatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of the plays of these days have no time, so the gaps that hide them are left out of the curves.",
            locale: locale, bundle: #bundle,
            comment: "A note under the sessions. The variable is a percentage of the plays.")))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}

//
//  QuietWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// What the Falling Quiet report says, in plain words, for the chart, the table and the Markdown
/// alike. Each is in `locale`, which a view gives from its environment and the Markdown from its
/// own.
enum QuietWording {
  /// The months since the albums were added that the table shows, while the curves reach them.
  static let tableMonths = [1, 3, 6, 12, 24, 36, 60, 120]

  /// The name of a curve, as "Quiet for 3 months".
  static func name(of curve: QuietCurve, locale: Locale = .current) -> String {
    let months = curve.quietMonths.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Quiet for \(months)", locale: locale, bundle: #bundle,
        comment:
          "The name of a curve of albums going quiet: how many months with no plays make an album quiet. The variable is a number of months, such as 3 months."
      ))
  }

  /// A share, as "62%".
  static func share(_ share: Double, locale: Locale = .current) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// What a curve says: when half of the albums went quiet, with its range, or how many are still
  /// played at its end.
  static func summary(of curve: QuietCurve, level: Double, locale: Locale = .current) -> String? {
    let quiet = curve.quietMonths.formatted(.months.locale(locale))
    guard let median = curve.median else {
      guard let last = curve.points.last else { return nil }
      let after = last.months.formatted(.months.locale(locale))
      let share = share(last.share, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "After \(after), \(share) of your albums have not yet gone \(quiet) without a play.",
          locale: locale, bundle: #bundle,
          comment:
            "How many albums are still played at the end of a curve. The first variable is a number of months since they were added, such as 24 months; the second a percentage; the third a number of months, such as 3 months."
        ))
    }
    let within = median.formatted(.months.locale(locale))
    let percent = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let lower = (curve.medianLower ?? median).formatted(.months.locale(locale))
    guard let upper = curve.medianUpper else {
      return String(
        localized: LocalizedStringResource(
          "Half of your albums go \(quiet) without a play within \(within) of being added (\(percent) range \(lower) or more).",
          locale: locale, bundle: #bundle,
          comment:
            "When half of the albums went quiet, with a range that does not end. The first variable is a number of months with no plays, such as 3 months; the second a number of months since they were added; the third a level, such as 95%; the fourth a number of months."
        ))
    }
    let end = upper.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Half of your albums go \(quiet) without a play within \(within) of being added (\(percent) range \(lower) to \(end)).",
        locale: locale, bundle: #bundle,
        comment:
          "When half of the albums went quiet, with its range. The first variable is a number of months with no plays, such as 3 months; the second a number of months since they were added; the third a level, such as 95%; the fourth and fifth numbers of months."
      ))
  }

  /// The months of the table that at least one curve reaches.
  static func rows(of quiet: AlbumQuiet) -> [Int] {
    let last = quiet.curves.compactMap { $0.points.last?.months }.max() ?? -1
    return tableMonths.filter { $0 <= last }
  }

  /// The share of a curve still played at a row of the table, or "—" past its end.
  static func cell(_ curve: QuietCurve, months: Int, locale: Locale = .current) -> String {
    curve.share(at: months).map { share($0.share, locale: locale) } ?? "—"
  }

  /// The heading of the column of the rows of the table.
  static func afterHeading(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Months after added", locale: locale, bundle: #bundle,
        comment:
          "The heading of the column of the months since albums were added, in a table of the share of albums still played."
      ))
  }

  /// "Albums added Jan 2020 – Jun 2022", or "Albums" when there are no months.
  static func title(of quiet: AlbumQuiet, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = quiet.window else {
      return String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle,
          comment: "The title of how long albums are played before they go quiet, with no months."
        ))
    }
    let span = window.formatted(PeriodSpanFormatStyle(timeZone: timeZone, locale: locale))
    return String(
      localized: LocalizedStringResource(
        "Albums added \(span)", locale: locale, bundle: #bundle,
        comment:
          "The title of how fast albums fade. The variable is a range of months, such as Jan 2020 – Jun 2022."
      ))
  }

  /// A warning when so many plays are estimated that the curves are less sure, or nil.
  static func warning(for quiet: AlbumQuiet, locale: Locale = .current) -> String? {
    guard quiet.estimatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: quiet.estimatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of these plays have no time and are estimated, because the snapshots are far apart, so these curves are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "A warning over how long albums are played before they go quiet. The variable is a percentage of the plays."
      ))
  }

  /// Why the curves cannot be drawn: the history has too few complete months.
  static func tooShort(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.quietMinimumMonths.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Following albums until they go quiet needs at least \(fewest) in full. Choose an earlier start in the settings.",
        locale: locale, bundle: #bundle,
        comment:
          "Why how long albums are played cannot be worked out. The variable is a number of months, such as 12 months."
      ))
  }

  /// The notes under the chart, in the order they are shown.
  static func notes(for quiet: AlbumQuiet, locale: Locale = .current) -> [String] {
    let albums = quiet.albums.formatted(.albums.locale(locale))
    let level = ChangesWording.timesIn100(quiet.level)
    let fewest = ListeningHistory.quietMinimumAlbums.formatted(.albums.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Each curve follows the \(albums) added in these months and played, from the month each was added. An album goes quiet in the first month after its first play that starts that many months with no plays.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under how long albums are played before they go quiet. The variable is a number of albums, such as 200 albums."
        )),
      String(
        localized: LocalizedStringResource(
          "An album still played, or quiet for too short a time yet, counts until its last month that could start a quiet run (the Kaplan–Meier estimate), so a curve does not fall just because the history ends.",
          locale: locale, bundle: #bundle,
          comment: "A note under how long albums are played before they go quiet.")),
      String(
        localized: LocalizedStringResource(
          "The shaded band holds the real share \(level) times in 100. A curve ends when fewer than \(fewest) are followed that long.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under how long albums are played before they go quiet. The first variable is a number, such as 95; the second a number of albums, such as 10 albums."
        )),
    ]
    if quiet.addedBefore > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(quiet.addedBefore) more albums were added before these months, so whether they were already quiet is not seen.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under how long albums are played before they go quiet. The variable is a number of albums."
          )))
    }
    if quiet.neverPlayed > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(quiet.neverPlayed) more albums added in these months were never played.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under how long albums are played before they go quiet. The variable is a number of albums."
          )))
    }
    if quiet.estimatedShare >= ChangesWording.noteShare
      && quiet.estimatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: quiet.estimatedShare, locale: locale)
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

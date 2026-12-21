//
//  FadingWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import iTunesArchive

/// What the Fading report says, in plain words, for the rows, VoiceOver and the Markdown alike.
/// Each is in `locale`, which a view gives from its environment and the Markdown from its own.
enum FadingWording {
  /// A share that is less than this is said to fade to almost nothing.
  static let nothingLeft = 0.01

  /// A number of months, rounded, as "4 months", with less than one as "less than a month".
  static func months(_ months: Double, locale: Locale = .current) -> String {
    guard months >= 0.95 else {
      return String(
        localized: LocalizedStringResource(
          "less than a month", locale: locale, bundle: #bundle,
          comment: "A half-life shorter than a month, put into a sentence."))
    }
    return Int(months.rounded()).formatted(.months.locale(locale))
  }

  /// The range of a half-life, as "2 months to 9 months".
  static func range(of album: AlbumFade, locale: Locale = .current) -> String {
    let lower = months(album.range.lowerBound, locale: locale)
    let upper = months(album.range.upperBound, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(lower) to \(upper)", locale: locale, bundle: #bundle,
        comment:
          "The range of a half-life. The variables are numbers of months, such as 2 months and 9 months."
      ))
  }

  /// The half-life of an album, as "Halfway in about 4 months", or "Half-life not known" when its
  /// range is too wide or longer than it has been followed.
  static func halfLife(of album: AlbumFade, locale: Locale = .current) -> String {
    guard album.isKnown else {
      return String(
        localized: LocalizedStringResource(
          "Half-life not known", locale: locale, bundle: #bundle,
          comment:
            "An album whose plays are too few or too steady to tell how fast it fades. A half-life is how long its share of the listening takes to fall halfway."
        ))
    }
    let months = months(album.halfLife, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Halfway in about \(months)", locale: locale, bundle: #bundle,
        comment:
          "How long an album's share of the listening takes to fall halfway to where it settles. The variable is a number of months, such as 4 months."
      ))
  }

  /// The half-life and its range, as "Halfway in about 4 months (95% range 2 months to 9 months)".
  static func words(for album: AlbumFade, level: Double, locale: Locale = .current) -> String {
    let level = level.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    let range = range(of: album, locale: locale)
    guard album.isKnown else {
      return String(
        localized: LocalizedStringResource(
          "Half-life not known (\(level) range \(range))", locale: locale, bundle: #bundle,
          comment:
            "An album whose half-life cannot be told. The variables are the level (95%) and the range of months (2 months to 120 months)."
        ))
    }
    let months = months(album.halfLife, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Halfway in about \(months) (\(level) range \(range))", locale: locale, bundle: #bundle,
        comment:
          "How long an album's share of the listening takes to fall halfway to where it settles. The variables are a number of months (4 months), the level (95%) and the range of months (2 months to 9 months)."
      ))
  }

  /// Where the share of an album settles, as "Settles at about 20% of its start", or "Fades to
  /// almost nothing".
  static func settles(_ album: AlbumFade, locale: Locale = .current) -> String {
    guard album.settles >= nothingLeft else {
      return String(
        localized: LocalizedStringResource(
          "Fades to almost nothing", locale: locale, bundle: #bundle,
          comment: "An album whose share of the listening falls to almost none."))
    }
    let share = album.settles.formatted(RoughPercentFormatStyle(locale: locale))
    return String(
      localized: LocalizedStringResource(
        "Settles at about \(share) of its start", locale: locale, bundle: #bundle,
        comment:
          "Where an album's share of the listening settles, as a part of its share when it was added. The variable is a percentage."
      ))
  }

  /// The month an album was added, as "Mar 2021".
  static func added(_ album: AlbumFade, timeZone: TimeZone, locale: Locale = .current) -> String {
    album.added.formatted(
      Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  /// "1,234 plays since Mar 2021".
  static func playsAndAdded(of album: AlbumFade, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let plays = Int(album.plays.rounded()).formatted(.plays.locale(locale))
    let added = added(album, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(plays) since \(added)", locale: locale, bundle: #bundle,
        comment:
          "The plays of an album since it was added. The first variable is a number of plays, such as 1,234 plays; the second is a month, such as Mar 2021."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for album: AlbumFade, level: Double, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let words = words(for: album, level: level, locale: locale)
    let settles = settles(album, locale: locale)
    let plays = playsAndAdded(of: album, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(words). \(settles). \(plays).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for an album that fades: its half-life, where it settles, and its plays since it was added."
      ))
  }

  /// "Albums added Jan 2020 – Jun 2022", or "Albums" when there are no months.
  static func title(of fading: AlbumFading, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = fading.window else {
      return String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle,
          comment: "The title of how fast albums fade, when there are no months."))
    }
    let span = window.formatted(PeriodSpanFormatStyle(timeZone: timeZone, locale: locale))
    return String(
      localized: LocalizedStringResource(
        "Albums added \(span)", locale: locale, bundle: #bundle,
        comment:
          "The title of how fast albums fade. The variable is a range of months, such as Jan 2020 – Jun 2022."
      ))
  }

  /// "A typical album falls halfway in about 4 months.", or nil.
  static func typical(of fading: AlbumFading, locale: Locale = .current) -> String? {
    guard let typical = fading.typicalHalfLife, !fading.albums.isEmpty else { return nil }
    let months = months(typical, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "A typical album’s share of your listening falls halfway to where it settles in about \(months).",
        locale: locale, bundle: #bundle,
        comment:
          "The half-life of a typical album. The variable is a number of months, such as 4 months."
      ))
  }

  /// A warning when so many plays are estimated that the half-lives are less sure, or nil.
  static func warning(for fading: AlbumFading, locale: Locale = .current) -> String? {
    guard fading.estimatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: fading.estimatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of these plays have no time and are estimated, because the snapshots are far apart, so these half-lives are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment: "A warning over how fast albums fade. The variable is a percentage of the plays."))
  }

  /// Why how fast the albums fade cannot be worked out: the history has too few complete months.
  static func tooShort(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.fadeMinimumMonths.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Fitting how albums fade needs at least \(fewest) in full. Choose an earlier start in the settings.",
        locale: locale, bundle: #bundle,
        comment:
          "Why how fast albums fade cannot be worked out. The variable is a number of months, such as 6 months."
      ))
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, locale: Locale = .current) -> String? {
    guard count > 0 else { return nil }
    return String(
      localized: LocalizedStringResource(
        "…and \(count) more albums.", locale: locale, bundle: #bundle,
        comment: "Under a list of albums cut short. The variable is how many more there are."))
  }

  /// The notes under the list, in the order they are shown.
  static func notes(for fading: AlbumFading, locale: Locale = .current) -> [String] {
    let level = ChangesWording.timesIn100(fading.level)
    let fewest = ListeningHistory.fadeMinimumMonths.formatted(.months.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "Each month counts an album’s share of all your listening from the month it was added, so playing more music overall is not fading. The share is fitted to a part that halves every half-life and a part that stays.",
          locale: locale, bundle: #bundle, comment: "A note under how fast albums fade.")),
      String(
        localized: LocalizedStringResource(
          "The albums are fitted together, so an album with few plays is drawn toward a typical album. A half-life is not known when its range is more than three doublings wide, or longer than the album has been followed.",
          locale: locale, bundle: #bundle, comment: "A note under how fast albums fade.")),
      String(
        localized: LocalizedStringResource(
          "In the chart, the line is the album’s share each month and the dashed line is the fit.",
          locale: locale, bundle: #bundle, comment: "A note under how fast albums fade.")),
      String(
        localized: LocalizedStringResource(
          "Each range holds the real half-life \(level) times in 100, so with hundreds of albums a few ranges miss.",
          locale: locale, bundle: #bundle,
          comment: "A note under how fast albums fade. The variable is a number, such as 95.")),
    ]
    if fading.addedBefore > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(fading.addedBefore) more albums were added before these months, so their start is not seen.",
            locale: locale, bundle: #bundle,
            comment: "A note under how fast albums fade. The variable is a number of albums.")))
    }
    if fading.tooFew > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(fading.tooFew) more albums have fewer than \(fewest) or too few plays to fit.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under how fast albums fade. The first variable is a number of albums; the second is a number of months, such as 6 months."
          )))
    }
    if fading.estimatedShare >= ChangesWording.noteShare
      && fading.estimatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: fading.estimatedShare, locale: locale)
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

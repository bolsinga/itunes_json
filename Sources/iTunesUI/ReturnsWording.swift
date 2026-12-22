//
//  ReturnsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation
import iTunesArchive

/// What the Going Back report says, in plain words, for the rows, VoiceOver and the Markdown
/// alike. Each is in `locale`, which a view gives from its environment and the Markdown from its
/// own.
enum ReturnsWording {
  /// A month, as "Mar 2021".
  static func month(_ date: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
    date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).year())
  }

  /// A number of months, rounded, as "14 months".
  static func months(_ months: Double, locale: Locale = .current) -> String {
    Int(max(1, months.rounded())).formatted(.months.locale(locale))
  }

  /// The name of a kind, for the picker and the headings.
  static func name(of kind: AlbumReturn.Kind) -> LocalizedStringResource {
    switch kind {
    case .comesBack:
      LocalizedStringResource(
        "Comes Back", bundle: #bundle,
        comment: "The name of the list of albums that are gone back to again and again.")
    case .stays:
      LocalizedStringResource(
        "Stays", bundle: #bundle,
        comment: "The name of the list of albums that keep being played month after month.")
    case .peakedOnce:
      LocalizedStringResource(
        "Peaked Once", bundle: #bundle,
        comment: "The name of the list of albums that were played a lot once and not again.")
    }
  }

  /// The words of a resource in `locale`.
  static func words(_ resource: LocalizedStringResource, locale: Locale) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }

  /// What the albums of a kind are, a sentence over its list.
  static func about(_ kind: AlbumReturn.Kind, locale: Locale = .current) -> String {
    switch kind {
    case .comesBack:
      return String(
        localized: LocalizedStringResource(
          "Albums you go back to again and again: two runs or more of months played far above their usual, with quiet months between.",
          locale: locale, bundle: #bundle,
          comment: "Over the list of albums that are gone back to again and again."))
    case .stays:
      return String(
        localized: LocalizedStringResource(
          "Albums you keep playing: each is played through in at least half of its months.",
          locale: locale, bundle: #bundle,
          comment: "Over the list of albums that keep being played month after month."))
    case .peakedOnce:
      let quiet = ListeningHistory.returnsQuietAfter.formatted(.months.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Albums with one run of months played far above their usual, and quiet for at least \(quiet) since.",
          locale: locale, bundle: #bundle,
          comment:
            "Over the list of albums that were played a lot once and not again. The variable is a number of months, such as 12 months."
        ))
    }
  }

  /// The main words of a row: how often it comes back, how much it is played, or when it peaked.
  static func headline(of album: AlbumReturn, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    switch album.kind {
    case .comesBack:
      let times = (album.episodes.count - 1).formatted(.times.locale(locale))
      let every = months(album.typicalReturn ?? 0, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "Back \(times), about every \(every)", locale: locale, bundle: #bundle,
          comment:
            "How often an album is gone back to. The first variable is a number of times, such as 3 times; the second a number of months, such as 14 months."
        ))
    case .stays:
      let share = album.playedThrough.formatted(
        .percent.precision(.fractionLength(0)).locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Played through in \(share) of its months", locale: locale, bundle: #bundle,
          comment:
            "How steadily an album is played: the part of its months with a play of each of its songs. The variable is a percentage."
        ))
    case .peakedOnce:
      let start =
        album.episodes.first.map { month($0.interval.start, timeZone: timeZone, locale: locale) }
        ?? ""
      let length = (album.episodes.first?.months.count ?? 0).formatted(.months.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Peaked in \(start) for \(length)", locale: locale, bundle: #bundle,
          comment:
            "When an album was played a lot, once. The first variable is a month, such as Mar 2021; the second a number of months, such as 3 months."
        ))
    }
  }

  /// The second words of a row: its latest run, or how long it has been quiet, or nil.
  static func detail(of album: AlbumReturn, timeZone: TimeZone, locale: Locale = .current)
    -> String?
  {
    switch album.kind {
    case .comesBack:
      guard let last = album.episodes.last else { return nil }
      let start = month(last.interval.start, timeZone: timeZone, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "Latest run from \(start)", locale: locale, bundle: #bundle,
          comment:
            "When an album that is gone back to was last played a lot. The variable is a month, such as Mar 2024."
        ))
    case .stays:
      return nil
    case .peakedOnce:
      let quiet = album.quietSince.formatted(.months.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Quiet for \(quiet) since", locale: locale, bundle: #bundle,
          comment:
            "How long an album has not been played a lot after its one run. The variable is a number of months, such as 40 months."
        ))
    }
  }

  /// "1,234 plays since Mar 2021".
  static func playsAndFrom(of album: AlbumReturn, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let plays = Int(album.plays.rounded()).formatted(.plays.locale(locale))
    let from = month(album.from, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(plays) since \(from)", locale: locale, bundle: #bundle,
        comment:
          "The plays of an album since it was added. The first variable is a number of plays, such as 1,234 plays; the second is a month, such as Mar 2021."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for album: AlbumReturn, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let headline = headline(of: album, timeZone: timeZone, locale: locale)
    let plays = playsAndFrom(of: album, timeZone: timeZone, locale: locale)
    guard let detail = detail(of: album, timeZone: timeZone, locale: locale) else {
      return String(
        localized: LocalizedStringResource(
          "\(headline). \(plays).", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for an album that keeps being played: how steadily, and its plays."
        ))
    }
    return String(
      localized: LocalizedStringResource(
        "\(headline). \(detail). \(plays).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for an album that is gone back to or peaked once: how often or when, its latest run or how long it has been quiet, and its plays."
      ))
  }

  /// "Albums played Jan 2020 – Jun 2022", or "Albums" when there are no months.
  static func title(of returns: AlbumReturns, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = returns.window else {
      return String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle,
          comment: "The title of which albums are gone back to, when there are no months."))
    }
    let span = window.formatted(PeriodSpanFormatStyle(timeZone: timeZone, locale: locale))
    return String(
      localized: LocalizedStringResource(
        "Albums played \(span)", locale: locale, bundle: #bundle,
        comment:
          "The title of which albums are gone back to. The variable is a range of months, such as Jan 2020 – Jun 2022."
      ))
  }

  /// "An album you come back to returns about every 14 months.", or nil.
  static func typical(of returns: AlbumReturns, locale: Locale = .current) -> String? {
    guard let typical = returns.typicalReturn else { return nil }
    let every = months(typical, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "An album you go back to returns about every \(every).", locale: locale, bundle: #bundle,
        comment:
          "How often a typical album that is gone back to returns. The variable is a number of months, such as 14 months."
      ))
  }

  /// A warning when so many plays are estimated that the runs are less sure, or nil.
  static func warning(for returns: AlbumReturns, locale: Locale = .current) -> String? {
    guard returns.estimatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: returns.estimatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of these plays have no time and are estimated, because the snapshots are far apart, so these runs are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "A warning over which albums are gone back to. The variable is a percentage of the plays."
      ))
  }

  /// Why the runs cannot be found: the history has too few complete months.
  static func tooShort(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.returnsMinimumMonths.formatted(.months.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Finding the albums you go back to needs at least \(fewest) in full. Choose an earlier start in the settings.",
        locale: locale, bundle: #bundle,
        comment:
          "Why which albums are gone back to cannot be worked out. The variable is a number of months, such as 12 months."
      ))
  }

  /// What a list that is cut at the limit says of the rest, or nil.
  static func more(_ count: Int, locale: Locale = .current) -> String? {
    FadingWording.more(count, locale: locale)
  }

  /// The notes under the list, in the order they are shown.
  static func notes(for returns: AlbumReturns, locale: Locale = .current) -> [String] {
    let factor = ListeningHistory.returnsPeakFactor.formatted(.number.locale(locale))
    let gap = ListeningHistory.returnsMinimumGap.formatted(.months.locale(locale))
    let fewest = ListeningHistory.returnsMinimumMonths.formatted(.months.locale(locale))
    var notes = [
      String(
        localized: LocalizedStringResource(
          "A run is months that an album’s share of all your listening is more than \(factor) times its usual share, with at least a play of each of its songs. Its usual share is the middle of its other months. Runs less than \(gap) apart are one.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under which albums are gone back to. The first variable is a number, such as 4; the second a number of months, such as 3 months."
        )),
      String(
        localized: LocalizedStringResource(
          "Each album is followed from the month it was added, or from the first month for one added before. In the chart, the line is its share each month, the dashed line is its usual share, and the shaded months are its runs.",
          locale: locale, bundle: #bundle, comment: "A note under which albums are gone back to.")),
    ]
    if returns.others > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(returns.others) more albums are played now and then without a run, or had their one run too lately to tell.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under which albums are gone back to. The variable is a number of albums."
          )))
    }
    if returns.tooFew > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(returns.tooFew) more albums are followed for fewer than \(fewest).",
            locale: locale, bundle: #bundle,
            comment:
              "A note under which albums are gone back to. The first variable is a number of albums; the second is a number of months, such as 12 months."
          )))
    }
    if returns.estimatedShare >= ChangesWording.noteShare
      && returns.estimatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: returns.estimatedShare, locale: locale)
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

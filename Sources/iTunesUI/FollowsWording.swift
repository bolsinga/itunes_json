//
//  FollowsWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// What the What Follows report says (RFC 0008, Step 6), for the rows, VoiceOver and the Markdown
/// alike. Each is in `locale`, which a view gives from its environment and the Markdown from its
/// own.
enum FollowsWording {
  /// A share, as "62%".
  static func share(_ share: Double, locale: Locale = .current) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// "Artist after artist, Jan 2 – Mar 31, 2022", or the same of albums.
  static func title(of follows: WhatFollows, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = follows.window else {
      return ChangesWording.name(of: follows.subject, locale: locale)
    }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return follows.subject == .album
      ? String(
        localized: LocalizedStringResource(
          "Album after album, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of which album tends to be played right after another. The variable is a range of days."
        ))
      : String(
        localized: LocalizedStringResource(
          "Artist after artist, \(days)", locale: locale, bundle: #bundle,
          comment:
            "The title of which artist tends to be played right after another. The variable is a range of days."
        ))
  }

  /// The sentences over the list: how often the next song stays, and how many pairs are listed.
  static func summaries(of follows: WhatFollows, locale: Locale = .current) -> [String] {
    guard follows.steps > 0 else { return [] }
    let steps = follows.steps.formatted(.songs.locale(locale))
    let same = share(Double(follows.same) / Double(follows.steps), locale: locale)
    let other = share(Double(follows.changes) / Double(follows.steps), locale: locale)
    let withinAlbum = share(Double(follows.withinAlbum) / Double(follows.steps), locale: locale)
    let fewest = ListeningHistory.followMinimumCount.formatted(.times.locale(locale))
    var lines = [
      follows.subject == .album
        ? String(
          localized: LocalizedStringResource(
            "Of \(steps) followed by another, \(same) were followed by a song of the same album and \(other) by one of another.",
            locale: locale, bundle: #bundle,
            comment:
              "How often the next song is of the same album. The first variable is a number of songs, such as 1,200 songs; the second and third are percentages of them."
          ))
        : follows.withinAlbum > 0
          ? String(
            localized: LocalizedStringResource(
              "Of \(steps) followed by another, \(same) were followed by a song of the same artist, \(withinAlbum) by another artist of the same album, and \(other) by one of another.",
              locale: locale, bundle: #bundle,
              comment:
                "How often the next song is of the same artist, of another artist of the same album, as on a compilation, or of another. The first variable is a number of songs, such as 1,200 songs; the others are percentages of them."
            ))
          : String(
            localized: LocalizedStringResource(
              "Of \(steps) followed by another, \(same) were followed by a song of the same artist and \(other) by one of another.",
              locale: locale, bundle: #bundle,
              comment:
                "How often the next song is of the same artist. The first variable is a number of songs, such as 1,200 songs; the second and third are percentages of them."
            ))
    ]
    if follows.changes > 0 {
      let paused = share(Double(follows.afterPause) / Double(follows.changes), locale: locale)
      lines.append(
        String(
          localized: LocalizedStringResource(
            "\(paused) of the changes came after a pause between sessions.", locale: locale,
            bundle: #bundle,
            comment:
              "How many of the changes from one artist or album to another came after a pause in the listening. The variable is a percentage of the changes."
          )))
    }
    if !follows.pairs.isEmpty {
      lines.append(
        String(
          localized: LocalizedStringResource(
            "\(follows.pairs.count) pairs came up at least \(fewest) and more often than chance.",
            locale: locale, bundle: #bundle,
            comment:
              "How many pairs of artists or albums are listed, one played right after the other. The first variable is a number of pairs; the second a number of times, such as 3 times."
          ))
      )
    }
    return lines
  }

  /// How often a pair came up: "240 times".
  static func headline(of pair: FollowPair, locale: Locale = .current) -> String {
    pair.count.formatted(.times.locale(locale))
  }

  /// How it compares with chance: "3.2 times as often as chance".
  static func detail(of pair: FollowPair, locale: Locale = .current) -> String {
    let lift = pair.lift.formatted(.number.precision(.fractionLength(1)).locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(lift) times as often as chance", locale: locale, bundle: #bundle,
        comment:
          "How much more often one artist or album came right after another than chance would have it. The variable is a number with a decimal, such as 3.2."
      ))
  }

  /// A pair as "X, then Y", with the artists of albums.
  static func pair(_ pair: FollowPair, locale: Locale = .current) -> String {
    let from = MarkdownWords.name(pair.fromTitle, artist: pair.fromArtist, locale: locale)
    let to = MarkdownWords.name(pair.toTitle, artist: pair.toArtist, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(from), then \(to)", locale: locale, bundle: #bundle,
        comment:
          "An artist or album played right before another. The variables are their names.")
    )
  }

  /// What VoiceOver reads as the name of a row: "3. X, then Y".
  static func accessibilityLabel(of pair: FollowPair, place: Int, locale: Locale = .current)
    -> String
  {
    RowWording.accessibilityLabel(
      place: place, title: Self.pair(pair, locale: locale), artist: nil, locale: locale)
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(for pair: FollowPair, locale: Locale = .current) -> String {
    let headline = headline(of: pair, locale: locale)
    let detail = detail(of: pair, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(headline), \(detail).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a pair of artists or albums. The first variable is a number of times, such as 12 times; the second how that compares with chance."
      ))
  }

  /// Why nothing follows, when the gaps were not split into sessions.
  static func noSessions(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "What follows what needs sessions, and the gaps between songs do not split into them. See Sessions.",
        locale: locale, bundle: #bundle,
        comment: "Why what follows what is empty. Sessions is the name of a report."))
  }

  /// Why no pairs are listed.
  static func noPairs(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.followMinimumCount.formatted(.times.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "No pair came up at least \(fewest) and more often than chance.", locale: locale,
        bundle: #bundle,
        comment:
          "Why what follows what is empty. The variable is a number of times, such as 3 times."))
  }

  /// A warning when so many plays have no time that steps are missed, or nil.
  static func warning(for follows: WhatFollows, locale: Locale = .current) -> String? {
    guard follows.undatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: follows.undatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of the plays of these days have no time, so many steps from one song to the next are missed and these pairs are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment: "A warning over what follows what. The variable is a percentage of the plays."))
  }

  /// The notes under the list, in the order they are shown.
  static func notes(for follows: WhatFollows, locale: Locale = .current) -> [String] {
    var notes = [
      String(
        localized: LocalizedStringResource(
          "A pair is a song and the next one played, by different artists or of different albums, in a session or after a pause between sessions, however long.",
          locale: locale, bundle: #bundle, comment: "A note under what follows what.")),
      String(
        localized: LocalizedStringResource(
          "Chance gives each a share of the changes away from the first as large as its share of all the changes into the others.",
          locale: locale, bundle: #bundle, comment: "A note under what follows what.")),
      String(
        localized: LocalizedStringResource(
          "The pairs most above chance are first.", locale: locale, bundle: #bundle,
          comment: "A note under what follows what.")),
    ]
    if follows.subject == .artist {
      notes.insert(
        String(
          localized: LocalizedStringResource(
            "A song followed by another artist of the same album, as on a compilation, is not a pair, since the album chose who came next.",
            locale: locale, bundle: #bundle, comment: "A note under what follows what of artists.")),
        at: 1)
    }
    if follows.undatedShare >= ChangesWording.noteShare
      && follows.undatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: follows.undatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of the plays of these days have no time, and the step to one is left out, since the plays with no time may be before it.",
            locale: locale, bundle: #bundle,
            comment: "A note under what follows what. The variable is a percentage of the plays.")))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}

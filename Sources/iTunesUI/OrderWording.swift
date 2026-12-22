//
//  OrderWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import iTunesArchive

/// What the In Order report says (RFC 0008, Step 6), for the rows, VoiceOver and the Markdown
/// alike. Each is in `locale`, which a view gives from its environment and the Markdown from its
/// own.
enum OrderWording {
  /// A share, as "62%".
  static func share(_ share: Double, locale: Locale = .current) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// The name of a kind, for the picker and the headings.
  static func name(of kind: AlbumOrder.Kind) -> LocalizedStringResource {
    switch kind {
    case .inOrder:
      LocalizedStringResource(
        "In Order", bundle: #bundle,
        comment: "The name of the list of albums whose songs are played in the album's order.")
    case .shuffled:
      LocalizedStringResource(
        "Shuffled", bundle: #bundle,
        comment: "The name of the list of albums whose songs are played out of the album's order.")
    case .whole:
      LocalizedStringResource(
        "Played Through", bundle: #bundle,
        comment: "The name of the list of albums played from start to end, in order.")
    }
  }

  /// What the albums of a kind are, a sentence over its list.
  static func about(_ kind: AlbumOrder.Kind, locale: Locale = .current) -> String {
    switch kind {
    case .inOrder:
      return String(
        localized: LocalizedStringResource(
          "Albums whose runs are most often in the album’s order.", locale: locale,
          bundle: #bundle,
          comment:
            "Over the list of albums whose songs are played in order. A run is songs of one album played one after another."
        ))
    case .shuffled:
      return String(
        localized: LocalizedStringResource(
          "Albums whose runs are most often out of the album’s order.", locale: locale,
          bundle: #bundle,
          comment:
            "Over the list of albums whose songs are shuffled. A run is songs of one album played one after another."
        ))
    case .whole:
      let part = share(ListeningHistory.albumOrderWhole, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "Albums played through most often: a run in order of at least \(part) of the album’s tracks.",
          locale: locale, bundle: #bundle,
          comment:
            "Over the list of albums played from start to end. The variable is a percentage, such as 80%."
        ))
    }
  }

  /// "Albums, Jan 2 – Mar 31, 2022", or "Albums" when there are no days.
  static func title(of order: AlbumOrder, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    guard let window = order.window else {
      return String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle,
          comment: "The title of which albums are played in order, with no days."))
    }
    let days = ChangesWording.days(of: window, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Albums in sessions, \(days)", locale: locale, bundle: #bundle,
        comment:
          "The title of which albums are played in order and which are shuffled. The variable is a range of days."
      ))
  }

  /// The sentences over the list: the runs, how many are in order against chance, the albums
  /// played through, and where the songs of the sessions are.
  static func summaries(of order: AlbumOrder, locale: Locale = .current) -> [String] {
    guard order.runs > 0 else { return [] }
    let fewest = ListeningHistory.albumOrderRunSongs.formatted(.songs.locale(locale))
    let runs = order.runs.formatted(.times.locale(locale))
    let inOrder = share(Double(order.inOrder) / Double(order.runs), locale: locale)
    let shuffled = share(Double(order.shuffled) / Double(order.runs), locale: locale)
    let chance = order.chanceInOrder.formatted(
      .percent.precision(.significantDigits(1...2)).locale(locale))
    let whole = order.whole.formatted(.times.locale(locale))
    let songs = order.songs.formatted(.songs.locale(locale))
    let inOrderSongs = share(
      Double(order.inOrderSongs) / Double(max(1, order.songs)), locale: locale)
    let shuffledSongs = share(
      Double(order.shuffledSongs) / Double(max(1, order.songs)), locale: locale)
    var lines = [
      String(
        localized: LocalizedStringResource(
          "You played \(fewest) or more of one album one after another \(runs).", locale: locale,
          bundle: #bundle,
          comment:
            "How many runs of an album there were. The first variable is a number of songs, such as 3 songs; the second a number of times, such as 120 times."
        )),
      String(
        localized: LocalizedStringResource(
          "\(inOrder) of these runs were in the album’s order and \(shuffled) were shuffled. In a random order, about \(chance) would be in order.",
          locale: locale, bundle: #bundle,
          comment:
            "How often runs of an album are in order. The first and second variables are percentages of the runs; the third the percentage that chance would give."
        )),
      String(
        localized: LocalizedStringResource(
          "You played an album through in order \(whole).", locale: locale, bundle: #bundle,
          comment:
            "How often an album was played from start to end. The variable is a number of times, such as 60 times."
        )),
      String(
        localized: LocalizedStringResource(
          "Of the \(songs) played in sessions, \(inOrderSongs) were in runs in order, \(shuffledSongs) in shuffled runs, and the rest among the songs of other albums.",
          locale: locale, bundle: #bundle,
          comment:
            "Where the songs of the sessions were. The first variable is a number of songs, such as 1,200 songs; the second and third are percentages of them."
        )),
    ]
    if order.resumed > 0 {
      lines.insert(
        String(
          localized: LocalizedStringResource(
            "\(order.resumed) runs went on after a pause, with the next song played picking the album up where it stopped.",
            locale: locale, bundle: #bundle,
            comment:
              "How many runs of an album were paused and picked up again. A run is songs of one album played one after another. The variable is a number of runs."
          )), at: 2)
    }
    return lines
  }

  /// The main words of a row: its share of runs in order or shuffled, or how often it was played
  /// through.
  static func headline(of album: AlbumRuns, kind: AlbumOrder.Kind, locale: Locale = .current)
    -> String
  {
    switch kind {
    case .inOrder:
      let share = share(album.inOrderShare, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "\(share) in order", locale: locale, bundle: #bundle,
          comment: "The share of the runs of an album in its order. The variable is a percentage."
        ))
    case .shuffled:
      let share = share(album.shuffledShare, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "\(share) shuffled", locale: locale, bundle: #bundle,
          comment:
            "The share of the runs of an album out of its order. The variable is a percentage.")
      )
    case .whole:
      let times = album.whole.formatted(.times.locale(locale))
      return String(
        localized: LocalizedStringResource(
          "Played through \(times)", locale: locale, bundle: #bundle,
          comment:
            "How often an album was played from start to end. The variable is a number of times, such as 3 times."
        ))
    }
  }

  /// "14 runs, the latest Mar 5, 2022".
  static func detail(of album: AlbumRuns, timeZone: TimeZone, locale: Locale = .current)
    -> String
  {
    let latest = album.latest.formatted(
      Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: timeZone))
    return String(
      localized: LocalizedStringResource(
        "\(album.runs) runs, the latest \(latest)", locale: locale, bundle: #bundle,
        comment:
          "How many runs an album has, and when the latest was. A run is songs of one album played one after another. The first variable is a number; the second a date."
      ))
  }

  /// What VoiceOver reads for a row.
  static func accessibilityValue(
    for album: AlbumRuns, kind: AlbumOrder.Kind, timeZone: TimeZone, locale: Locale = .current
  ) -> String {
    let headline = headline(of: album, kind: kind, locale: locale)
    let detail = detail(of: album, timeZone: timeZone, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(headline). \(detail).", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for a row of the albums played in order. The variables are its share and its runs."
      ))
  }

  /// Why there are no runs, when the gaps were not split into sessions.
  static func noSessions(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Albums in order need sessions, and the gaps between songs do not split into them. See Sessions.",
        locale: locale, bundle: #bundle,
        comment: "Why which albums are played in order is empty. Sessions is the name of a report."
      ))
  }

  /// Why there are no runs, when no album had enough songs one after another.
  static func noRuns(locale: Locale = .current) -> String {
    let fewest = ListeningHistory.albumOrderRunSongs.formatted(.songs.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "No session has \(fewest) or more of one album one after another.", locale: locale,
        bundle: #bundle,
        comment:
          "Why which albums are played in order is empty. The variable is a number of songs, such as 3 songs."
      ))
  }

  /// A warning when so many plays have no time that runs are broken, or nil.
  static func warning(for order: AlbumOrder, locale: Locale = .current) -> String? {
    guard order.undatedShare > ChangesWording.warningShare else { return nil }
    let share = ChangesWording.estimatedShare(of: order.undatedShare, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(share) of the plays of these days have no time, so many runs are broken and these shares are less sure. When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "A warning over which albums are played in order. The variable is a percentage of the plays."
      ))
  }

  /// The notes under the list, in the order they are shown.
  static func notes(for order: AlbumOrder, locale: Locale = .current) -> [String] {
    let fewest = ListeningHistory.albumOrderRunSongs.formatted(.songs.locale(locale))
    let runs = ListeningHistory.albumOrderMinimumRuns
    var notes = [
      String(
        localized: LocalizedStringResource(
          "A run is \(fewest) or more of one album played one after another. It is in order when each song is a later track than the one before, leaving out at most one, or one of the first tracks of the next disc. A run goes on after a pause, however long, when the next song played picks the album up where it stopped.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under which albums are played in order. The variable is a number of songs, such as 3 songs."
        )),
      String(
        localized: LocalizedStringResource(
          "The chance is the share of these runs that would be in order if each were in a random order of its album’s songs.",
          locale: locale, bundle: #bundle, comment: "A note under which albums are played in order."
        )
      ),
      String(
        localized: LocalizedStringResource(
          "Each bar is an album’s runs: those in order from the left, and the shuffled ones after them.",
          locale: locale, bundle: #bundle, comment: "A note under which albums are played in order."
        )
      ),
      String(
        localized: LocalizedStringResource(
          "An album is listed when it has at least \(runs) runs.", locale: locale,
          bundle: #bundle,
          comment:
            "A note under which albums are played in order. A run is songs of one album played one after another. The variable is a number."
        )),
    ]
    if order.unnumbered > 0 {
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out: \(order.unnumbered) runs of albums whose songs have no track numbers, or share one.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under which albums are played in order. A run is songs of one album played one after another. The variable is a number of runs."
          )))
    }
    if order.undatedShare >= ChangesWording.noteShare
      && order.undatedShare <= ChangesWording.warningShare
    {
      let share = ChangesWording.estimatedShare(of: order.undatedShare, locale: locale)
      notes.append(
        String(
          localized: LocalizedStringResource(
            "\(share) of the plays of these days have no time, and a run ends at one, since the plays with no time are somewhere before it.",
            locale: locale, bundle: #bundle,
            comment:
              "A note under which albums are played in order. The variable is a percentage of the plays."
          )))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    return notes
  }
}

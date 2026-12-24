//
//  AddedWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of the Added report (RFC 0008, Step 7), which counts songs and never says plays. Each
/// is in `locale`, which a view gives from its environment, and the Markdown from its own.
enum AddedWording {
  /// "1,204 songs, 96 albums, 31 new artists, 3 days, 4 hours of music".
  static func summary(of year: some AddedPeriod, locale: Locale = .current) -> String {
    [
      year.songs.formatted(.songs.locale(locale)), year.albums.formatted(.albums.locale(locale)),
      year.newArtists.formatted(.newArtists.locale(locale)), music(year.duration, locale: locale),
    ].formatted(.list(type: .and, width: .narrow).locale(locale))
  }

  /// "96 albums, 31 new artists, 3 days, 4 hours of music", the summary of a year or a month with
  /// no songs.
  static func details(of year: some AddedPeriod, locale: Locale = .current) -> String {
    [
      year.albums.formatted(.albums.locale(locale)),
      year.newArtists.formatted(.newArtists.locale(locale)), music(year.duration, locale: locale),
    ].formatted(.list(type: .and, width: .narrow).locale(locale))
  }

  /// "3 days, 4 hours of music".
  static func music(_ milliseconds: Int, locale: Locale = .current) -> String {
    let time = milliseconds.formatted(.musicTime.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(time) of music", locale: locale, bundle: #bundle,
        comment:
          "How long the songs added in a period play. The variable is a time, such as 3 days, 4 hours."
      ))
  }

  /// "140 songs so far this year; 210 by this date last year".
  static func soFar(_ soFar: AdditionsSoFar, locale: Locale = .current) -> String {
    let songs = soFar.songs.formatted(.songs.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(songs) so far this year; \(soFar.lastYearSongs) by this date last year",
        locale: locale, bundle: #bundle,
        comment:
          "The songs added to the library this year and by the same date last year. The first variable is a number of songs, such as 140 songs; the second is a number of songs."
      ))
  }

  /// "2,034 added in bulk, on 12 days", or nil when the year or month has none.
  static func bulk(of year: some AddedPeriod, locale: Locale = .current) -> String? {
    guard year.bulkSongs > 0 else { return nil }
    let days = year.bulkDays.formatted(.days.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(year.bulkSongs) added in bulk, on \(days)", locale: locale, bundle: #bundle,
        comment:
          "The songs of a year or a month that were added to the library in bulk. The first variable is a number of songs; the second is a number of days, such as 12 days."
      ))
  }

  /// What the dotted part of a bar is: "Added in bulk (100+ songs in a day, and at least 2% of the
  /// library then)".
  static func bulkLegend(locale: Locale = .current) -> String {
    let share = ListeningHistory.bulkShare.formatted(.percent.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Added in bulk (\(ListeningHistory.bulkSongs)+ songs in a day, and at least \(share) of the library then)",
        locale: locale, bundle: #bundle,
        comment:
          "The legend of the dotted part of a bar. The first variable is the fewest songs of a day added in bulk; the second is a percentage of the songs already in the library."
      ))
  }

  /// What a cut bar is, or nil when no bar is cut.
  /// - Parameter first: The first year of the history, whose bulk days are when the library was
  ///   probably set up.
  static func cutNote(_ cut: [YearAdditions], first: Int?, locale: Locale = .current) -> String? {
    guard !cut.isEmpty else { return nil }
    let years = cut.map { String($0.year) }.formatted(.list(type: .and).locale(locale))
    let songs = cut.reduce(0) { $0 + $1.bulkSongs }
    let setUp = cut.contains { $0.year == first }
    let resource: LocalizedStringResource =
      switch (setUp, cut.count == 1) {
      case (true, true):
        LocalizedStringResource(
          "In \(years), \(songs) songs were added in bulk, probably when the library was first set up. The scale leaves them out so the other years can be read, and its bar is cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart with one cut bar, of the first year. The first variable is a year; the second is a number of songs."
        )
      case (true, false):
        LocalizedStringResource(
          "In \(years), \(songs) songs were added in bulk, probably when the library was first set up. The scale leaves them out so the other years can be read, and their bars are cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart with several cut bars, the first year among them. The first variable is a list of years; the second is a number of songs."
        )
      case (false, true):
        LocalizedStringResource(
          "In \(years), \(songs) songs were added in bulk. The scale leaves them out so the other years can be read, and its bar is cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart with one cut bar. The first variable is a year; the second is a number of songs."
        )
      case (false, false):
        LocalizedStringResource(
          "In \(years), \(songs) songs were added in bulk. The scale leaves them out so the other years can be read, and their bars are cut with the real number on top.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under a chart with several cut bars. The first variable is a list of years; the second is a number of songs."
        )
      }
    return String(localized: resource)
  }

  /// "1,204 songs added", the songs added in a year or on a day.
  static func added(_ songs: Int, locale: Locale = .current) -> String {
    let songs = songs.formatted(.songs.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(songs) added", locale: locale, bundle: #bundle,
        comment:
          "The songs added to the library in a year or on a day. The variable is a number of songs, such as 1,204 songs."
      ))
  }

  /// "Added in bulk", of a day.
  static func inBulk(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Added in bulk", locale: locale, bundle: #bundle,
        comment: "A line of the tooltip of a day that songs were added to the library in bulk on."))
  }

  /// The notes under the calendar of the songs added, which count an album on a day.
  static func calendarNotes(locale: Locale = .current) -> [String] {
    [
      countedOnce(locale: locale),
      String(
        localized: LocalizedStringResource(
          "An album is counted on the day its first song was added.", locale: locale,
          bundle: #bundle, comment: "A note under the calendar of the songs added to the library.")),
    ]
  }

  /// What the pointer on the bar of a year says.
  static func tooltip(for key: String, in years: [YearAdditions], locale: Locale = .current)
    -> ChartTooltipContent?
  {
    years.first { String($0.year) == key }.map { year in
      ChartTooltipContent(
        title: key,
        lines: [
          added(year.songs, locale: locale), year.albums.formatted(.albums.locale(locale)),
          year.newArtists.formatted(.newArtists.locale(locale)),
          music(year.duration, locale: locale),
        ] + [bulk(of: year, locale: locale)].compactMap { $0 })
    }
  }

  /// The heading of the report.
  static func title(locale: Locale = .current) -> String {
    ListeningWording(measure: .additions, locale: locale).eachYear
  }

  /// "A song is counted once, …", which every chart of the songs added says.
  static func countedOnce(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "A song is counted once, at the first date it was added, even when Music replaced it with another.",
        locale: locale, bundle: #bundle,
        comment:
          "A note under the chart of the songs added to the library. Music is the name of the app."
      ))
  }

  /// The notes under the chart of the songs added each year.
  /// - Parameter gone: The songs that are no longer in the library.
  /// - Parameter inLibrary: Whether they are left out, rather than counted.
  static func notes(gone: Int = 0, inLibrary: Bool = false, locale: Locale = .current) -> [String] {
    var notes = [countedOnce(locale: locale)]
    if gone > 0, inLibrary {
      let songs = gone.formatted(.songs.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out: \(songs) no longer in the library.", locale: locale, bundle: #bundle,
            comment:
              "A note under the chart of the songs added: songs that were removed from the library are not counted, as asked. The variable is a number of songs, such as 312 songs."
          )))
    } else if gone > 0 {
      let songs = gone.formatted(.songs.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Counted: \(songs) no longer in the library.", locale: locale, bundle: #bundle,
            comment:
              "A note under the chart of the songs added: songs that were removed from the library are still counted. The variable is a number of songs, such as 312 songs."
          )))
    }
    return notes + [
      String(
        localized: LocalizedStringResource(
          "Albums and new artists are those whose first song was added in the year.",
          locale: locale, bundle: #bundle,
          comment: "A note under the chart of the songs added to the library."
        ))
    ]
  }
}

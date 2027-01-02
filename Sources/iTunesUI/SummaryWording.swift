//
//  SummaryWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// The words of the Summary report, in `locale`. The window shows them and its Markdown has them,
/// in the layout that `tunes report` shares.
struct SummaryWording: ListeningSummaryWording {
  var timeZone: TimeZone
  var locale: Locale = .current

  /// "March 2026", in the words and order of `locale`.
  func monthName(_ month: Int, of year: Int) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    guard let date = calendar.date(from: DateComponents(year: year, month: month)) else {
      return String(year)
    }
    var style = Date.FormatStyle(locale: locale).month(.wide).year()
    style.timeZone = timeZone
    return date.formatted(style)
  }

  func title(of period: PlayPeriod) -> String {
    switch period {
    case .allTime:
      String(
        localized: LocalizedStringResource(
          "Summary of all time", locale: locale, bundle: #bundle,
          comment: "The title of the Summary report of the whole history."))
    case .year(let year):
      String(
        localized: LocalizedStringResource(
          "Summary of \(String(year))", locale: locale, bundle: #bundle,
          comment: "The title of the Summary report of a year. The variable is the year."))
    case .month(let year, let month):
      String(
        localized: LocalizedStringResource(
          "Summary of \(monthName(month, of: year))", locale: locale, bundle: #bundle,
          comment:
            "The title of the Summary report of a month. The variable is the month and its year, such as March 2026."
        ))
    }
  }

  func plays(_ plays: Int) -> String { plays.formatted(.plays.locale(locale)) }

  func playTime(milliseconds: Int) -> String {
    ReportWording.playTime(duration(milliseconds: milliseconds), locale: locale)
  }

  func artists(_ artists: Int) -> String { artists.formatted(.artists.locale(locale)) }

  func playedThrough(albums: Int, times: Int, window: PlayedThroughWindow, period: PlayPeriod)
    -> String
  {
    switch window {
    case .days(let days):
      let albums = albums.formatted(.albums.locale(locale))
      let times = times.formatted(.times.locale(locale))
      let range = ChangesWording.days(of: days, timeZone: timeZone, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "Albums played: \(albums), \(times), \(range)", locale: locale,
          bundle: #bundle,
          comment:
            "A line of the Summary report. The variables are a number of albums (such as 55 albums), the times they were played through (such as 61 times), and the days that have plays with times (such as Mar 1 – 31, 2026)."
        ))
    case .noDays:
      let name: String? =
        switch period {
        case .allTime: nil
        case .year(let year): String(year)
        case .month(let year, let month): monthName(month, of: year)
        }
      if let name {
        return String(
          localized: LocalizedStringResource(
            "No plays of \(name) have times, so the albums played are not known.",
            locale: locale, bundle: #bundle,
            comment:
              "A line of the Summary report. The variable is a year or a month, such as March 2026."
          ))
      }
      return PlayedThroughDays.noSessions.text(timeZone: timeZone, locale: locale)
    case .noSessions:
      return PlayedThroughDays.noSessions.text(timeZone: timeZone, locale: locale)
    }
  }

  var topAlbums: String {
    String(
      localized: LocalizedStringResource(
        "Top albums played", locale: locale, bundle: #bundle,
        comment:
          "The heading of the albums played through in order the most times in the Summary report."
      ))
  }

  var topArtists: String {
    String(
      localized: LocalizedStringResource(
        "Top artists", locale: locale, bundle: #bundle,
        comment: "The heading of the most played artists in the Summary report."))
  }

  func topAlbums(from year: Int) -> String {
    String(
      localized: LocalizedStringResource(
        "Top albums from \(String(year)) played", locale: locale, bundle: #bundle,
        comment:
          "The heading of the albums of the songs from a year, its new music, played through in order the most times, in the Summary report. The variable is the year."
      ))
  }

  var noPlays: String {
    String(
      localized: LocalizedStringResource(
        "No plays.", locale: locale, bundle: #bundle,
        comment: "What the table of the artists of the Summary report says when it has no rows."))
  }

  var noAlbumsPlayedThrough: String {
    String(
      localized: LocalizedStringResource(
        "No albums played.", locale: locale, bundle: #bundle,
        comment: "What a table of the albums of the Summary report says when it has no rows."))
  }

  var playedThroughColumn: String {
    String(
      localized: LocalizedStringResource(
        "Played", locale: locale, bundle: #bundle,
        comment:
          "The heading of the column of the times each album was played through in order, in a table."
      ))
  }

  var rankColumn: String {
    String(
      localized: LocalizedStringResource(
        "Rank", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the places in a table of the most played."))
  }

  var albumColumn: String {
    String(
      localized: LocalizedStringResource(
        "Album", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the albums in a table of the most played."))
  }

  var artistColumn: String {
    String(
      localized: LocalizedStringResource(
        "Artist", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the artists in a table of the most played."))
  }

  var playsColumn: String {
    String(
      localized: LocalizedStringResource(
        "Plays", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the plays in a table."))
  }

  var playTimeColumn: String {
    String(
      localized: LocalizedStringResource(
        "Play Time", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the play time in a table."))
  }

  var variousArtists: String {
    String(
      localized: LocalizedStringResource(
        "Various Artists", locale: locale, bundle: #bundle,
        comment: "The artist of a compilation in a table of the most played albums."))
  }

  func number(_ value: Int) -> String { value.formatted(.number.locale(locale)) }

  /// In days, hours and minutes, such as "33 days, 8 hr, 9 min", since a year's plays run to
  /// hundreds of hours.
  func duration(milliseconds: Int) -> String {
    milliseconds.formatted(.playTime.locale(locale))
  }
}

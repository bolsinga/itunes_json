//
//  EnglishSummaryWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// The words of `tunes report`. The command line is English, so they are too, and its dates and
/// numbers are in the format of `locale`.
struct EnglishSummaryWording: ListeningSummaryWording {
  var timeZone: TimeZone
  var locale: Locale = .current

  func title(of period: PlayPeriod) -> String { "Listening report, \(period.name)" }
  func plays(_ plays: Int) -> String { "Plays: \(number(plays))" }
  func playTime(milliseconds: Int) -> String {
    "Play time: \(duration(milliseconds: milliseconds))"
  }
  func artists(_ artists: Int) -> String { "Artists: \(number(artists))" }

  func playedThrough(albums: Int, times: Int, window: PlayedThroughWindow, period: PlayPeriod)
    -> String
  {
    let known =
      switch window {
      case .noSessions:
        "not known, since too few plays have times to know the order they were played in."
      case .noDays: "not known, since no plays of \(period.name) have times."
      case .days(let days):
        "\(number(albums)) album(s), \(number(times)) time(s), \(days.daysText(timeZone: timeZone, locale: locale))."
      }
    return "Albums played: \(known)"
  }

  var topAlbums: String { "Top albums played" }
  var topArtists: String { "Top artists" }
  func topAlbums(from year: Int) -> String { "Top albums from \(year) played" }
  var noPlays: String { "No plays." }
  var noAlbumsPlayedThrough: String { "No albums played." }
  var rankColumn: String { "Rank" }
  var albumColumn: String { "Album" }
  var artistColumn: String { "Artist" }
  var playsColumn: String { "Plays" }
  var playTimeColumn: String { "Play Time" }
  var playedThroughColumn: String { "Played" }
  var variousArtists: String { "Various Artists" }
  func number(_ value: Int) -> String { value.formatted(.number.locale(locale)) }
  func duration(milliseconds: Int) -> String {
    PlayTime.format(milliseconds: milliseconds, locale: locale)
  }
}

//
//  ListeningReport.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation
import iTunesArchive

/// What `tunes report` prints for all time, a year or a month: the totals, the albums played
/// through in order, and the most played albums, artists and, for a year or a month, albums of
/// that year.
struct ListeningReport {
  /// The albums played through in order in the period. Only plays with times show the order, so
  /// it covers only the days whose plays have times.
  enum PlayedThrough: Equatable {
    /// Too few plays have times to split them into sessions.
    case noSessions
    /// No plays of the period have times.
    case noDays
    /// `albums` different albums were played through `times` times in all, on `days`.
    case albums(Int, times: Int, days: DateInterval)

    init(order: AlbumOrder, period: PlayPeriod, timeZone: TimeZone) throws {
      guard order.window != nil, order.split else {
        self = .noSessions
        return
      }
      guard let days = try order.days(in: period, timeZone: timeZone) else {
        self = .noDays
        return
      }
      let albums = try order.mostPlayedThrough(in: period, timeZone: timeZone, limit: .max)
      self = .albums(albums.count, times: albums.map(\.plays).reduce(0, +), days: days)
    }
  }

  var totals: PeriodTotals
  var playedThrough: PlayedThrough
  var albums: [RankedItem]
  var artists: [RankedItem]
  /// The most played albums of the songs from the year of the period, or nil for all time.
  var released: [RankedItem]?

  /// The year whose songs `released` has.
  private var year: Int? {
    switch totals.period {
    case .allTime: nil
    case .year(let year), .month(let year, _): year
    }
  }

  func markdown(timeZone: TimeZone, locale: Locale = .current) -> String {
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var lines = [
      "# Listening report, \(totals.period.name)", "",
      "- Plays: \(totals.plays.formatted(number))",
      "- Play time: \(totals.formattedPlayTime(locale: locale))",
      "- Artists: \(totals.artists.formatted(number))",
      "- Albums played through in order: \(playedThroughText(timeZone: timeZone, locale: locale))",
    ]
    lines += table("Top albums", of: albums, artists: true, locale: locale)
    lines += table("Top artists", of: artists, artists: false, locale: locale)
    if let released, let year {
      lines += table("Top albums from \(year)", of: released, artists: true, locale: locale)
    }
    return lines.joined(separator: "\n")
  }

  private func playedThroughText(timeZone: TimeZone, locale: Locale) -> String {
    switch playedThrough {
    case .noSessions:
      "not known, since too few plays have times to know the order they were played in."
    case .noDays:
      "not known, since no plays of \(totals.period.name) have times."
    case .albums(let albums, let times, let days):
      "\(albums.formatted(.number.locale(locale))) album(s), \(times.formatted(.number.locale(locale))) time(s), \(days.daysText(timeZone: timeZone, locale: locale))."
    }
  }

  /// A heading and a table of ranked items, or "No plays." when there are none. A compilation has
  /// no artist.
  private func table(_ title: String, of items: [RankedItem], artists: Bool, locale: Locale)
    -> [String]
  {
    let lines = ["", "## \(title)", ""]
    guard !items.isEmpty else { return lines + ["No plays."] }
    let number = IntegerFormatStyle<Int>.number.locale(locale)
    var table = MarkdownTable(
      columns: [.init("Rank", alignment: .trailing), .init(artists ? "Album" : "Artist")]
        + (artists ? [.init("Artist")] : [])
        + [.init("Plays", alignment: .trailing), .init("Play Time", alignment: .trailing)])
    for item in items {
      table.append(
        [item.rank.formatted(number), item.title]
          + (artists ? [item.artist ?? "Various Artists"] : [])
          + [item.plays.formatted(number), item.formattedPlayTime(locale: locale)])
    }
    return lines + table.lines
  }
}

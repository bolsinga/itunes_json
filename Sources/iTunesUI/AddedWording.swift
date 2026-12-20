//
//  AddedWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of the Added report (RFC 0008, Step 7), which counts songs and never says plays.
enum AddedWording {
  private static let words = ListeningWording(measure: .additions)

  /// "1 album" or "3 albums".
  static func albums(_ number: Int) -> String {
    "\(number.formatted()) \(number == 1 ? "album" : "albums")"
  }

  /// "1 new artist" or "3 new artists".
  static func newArtists(_ number: Int) -> String {
    "\(number.formatted()) new \(number == 1 ? "artist" : "artists")"
  }

  /// "3 days, 4 hours", in whole hours.
  static func time(_ milliseconds: Int, locale: Locale = .current) -> String {
    Duration.milliseconds(milliseconds).formatted(
      .units(
        allowed: [.days, .hours], width: .wide, fractionalPart: .hide(rounded: .towardZero)
      ).locale(locale))
  }

  /// "3 days, 4 hours of music".
  static func music(_ milliseconds: Int, locale: Locale = .current) -> String {
    "\(time(milliseconds, locale: locale)) of music"
  }

  /// "1,204 songs, 96 albums, 31 new artists, 3 days, 4 hours of music".
  static func summary(of year: YearAdditions, locale: Locale = .current) -> String {
    [
      words.count(year.songs), albums(year.albums), newArtists(year.newArtists),
      music(year.duration, locale: locale),
    ].joined(separator: ", ")
  }

  /// "140 songs so far this year; 210 by this date last year".
  static func soFar(_ soFar: AdditionsSoFar) -> String {
    "\(words.count(soFar.songs)) so far this year; \(soFar.lastYearSongs.formatted()) by this date last year"
  }

  /// "2,034 added in bulk, on 12 days", or nil when the year has none.
  static func bulk(of year: YearAdditions) -> String? {
    guard year.bulkSongs > 0 else { return nil }
    let days = "\(year.bulkDays.formatted()) \(year.bulkDays == 1 ? "day" : "days")"
    return "\(year.bulkSongs.formatted()) added in bulk, on \(days)"
  }

  /// What the dotted part of a bar is.
  static let bulkLegend =
    "Added in bulk (\(ListeningHistory.bulkSongs)+ songs in a day, and at least \(Int(ListeningHistory.bulkShare * 100))% of the library then)"

  /// What a cut bar is, or nil when no bar is cut.
  /// - Parameter first: The first year of the history, whose bulk days are when the library was
  ///   probably set up.
  static func cutNote(_ cut: [YearAdditions], first: Int?) -> String? {
    guard !cut.isEmpty else { return nil }
    let years = cut.map { String($0.year) }.formatted(.list(type: .and))
    let songs = cut.reduce(0) { $0 + $1.bulkSongs }
    let setUp =
      cut.contains { $0.year == first } ? ", probably when the library was first set up" : ""
    return
      "In \(years), \(songs.formatted()) songs were added in bulk\(setUp). The scale leaves them out so the other years can be read, and \(cut.count == 1 ? "its bar is" : "their bars are") cut with the real number on top."
  }

  /// What the pointer on the bar of a year says.
  static func tooltip(for key: String, in years: [YearAdditions], locale: Locale = .current)
    -> ChartTooltipContent?
  {
    years.first { String($0.year) == key }.map { year in
      ChartTooltipContent(
        title: key,
        lines: [
          "\(words.count(year.songs)) added", albums(year.albums), newArtists(year.newArtists),
          music(year.duration, locale: locale),
        ] + [bulk(of: year)].compactMap { $0 })
    }
  }

  /// The heading of the report.
  static var title: String { words.eachYear }

  static let notes = [
    "A song is counted once, at the first date it was added, even when Music replaced it with another.",
    "Albums and new artists are those whose first song was added in the year.",
  ]
}

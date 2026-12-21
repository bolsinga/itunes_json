//
//  AddedOnThisDateWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The words of the songs added on a date (RFC 0008, Step 7), which counts songs and never says
/// plays. Each is in `locale`, which a view gives from its environment, and the Markdown from its
/// own.
enum AddedOnThisDateWording {
  /// "Added on December 20".
  static func title(_ date: OnThisDate, locale: Locale = .current) -> String {
    let date = ReportWording.monthAndDay(month: date.month, day: date.day, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "Added on \(date)", locale: locale, bundle: #bundle,
        comment:
          "The title of the songs added to the library on a date in each year. The variable is a month and a day, such as December 20."
      ))
  }

  /// "2009: 2 albums, 24 songs", the heading of a year.
  static func heading(of year: DateAdditions, locale: Locale = .current) -> String {
    let name = String(year.year)
    let albums = year.albumCount.formatted(.albums.locale(locale))
    let songs = year.songs.formatted(.songs.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(name): \(albums), \(songs)", locale: locale, bundle: #bundle,
        comment:
          "The heading of a year of the songs added to the library on a date. The first variable is a year; the second is a number of albums, such as 2 albums; the third is a number of songs, such as 24 songs."
      ))
  }

  /// "Showing 10 of 42 albums", or nil when a year shows all of its albums.
  static func shown(of year: DateAdditions, locale: Locale = .current) -> String? {
    guard year.albums.count < year.albumCount else { return nil }
    let shown = year.albums.count.formatted(.number.locale(locale))
    let all = year.albumCount.formatted(.albums.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Showing \(shown) of \(all)", locale: locale, bundle: #bundle,
        comment:
          "Under the albums of a year when only those with the most songs added are shown. The first variable is a number; the second is a number of albums, such as 42 albums."
      ))
  }

  /// "Nothing added on this date."
  static func nothingAdded(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Nothing added on this date.", locale: locale, bundle: #bundle,
        comment: "What the report says when no songs were added to the library on the date."))
  }

  /// What the lists do not say by themselves.
  static func notes(locale: Locale = .current) -> [String] {
    [
      AddedWording.countedOnce(locale: locale),
      String(
        localized: LocalizedStringResource(
          "An album is counted on each date that songs of it were added.", locale: locale,
          bundle: #bundle,
          comment: "A note under the songs added to the library on a date in each year.")),
    ]
  }
}

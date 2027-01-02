//
//  CountFormatStyle.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// A number of things, in words of a locale with the plural that the number takes: "1 song",
/// "1,204 songs". The plurals are variations in the String Catalog, so a language with more forms
/// than English has them.
///
///     year.songs.formatted(.songs)
///     year.albums.formatted(.albums.locale(locale))
struct CountFormatStyle: FormatStyle {
  /// What is counted.
  enum Noun: String, Codable, Hashable, Sendable {
    case plays
    case songs
    case albums
    case artists
    case newArtists
    case days
    case years
    case halfYears
    case months
    case snapshots
    case times
  }

  var noun: Noun
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  func format(_ value: Int) -> String {
    String(localized: resource(value))
  }

  /// The words of the number, looked up in `locale`.
  func resource(_ value: Int) -> LocalizedStringResource {
    switch noun {
    case .plays:
      LocalizedStringResource(
        "\(value) plays", locale: locale, bundle: #bundle,
        comment: "A number of times that songs were played.")
    case .songs:
      LocalizedStringResource(
        "\(value) songs", locale: locale, bundle: #bundle, comment: "A number of songs.")
    case .albums:
      LocalizedStringResource(
        "\(value) albums", locale: locale, bundle: #bundle, comment: "A number of albums.")
    case .artists:
      LocalizedStringResource(
        "\(value) artists", locale: locale, bundle: #bundle,
        comment: "A number of artists, such as the artists played in a month.")
    case .newArtists:
      LocalizedStringResource(
        "\(value) new artists", locale: locale, bundle: #bundle,
        comment: "A number of artists whose first song was added to the library in a period.")
    case .days:
      LocalizedStringResource(
        "\(value) days", locale: locale, bundle: #bundle, comment: "A number of days.")
    case .years:
      LocalizedStringResource(
        "\(value) years", locale: locale, bundle: #bundle,
        comment: "A number of calendar years, the periods of a trend.")
    case .halfYears:
      LocalizedStringResource(
        "\(value) half-years", locale: locale, bundle: #bundle,
        comment: "A number of half-years, six month periods of a trend.")
    case .months:
      LocalizedStringResource(
        "\(value) months", locale: locale, bundle: #bundle,
        comment: "A number of months, such as how long an album takes to fade halfway.")
    case .snapshots:
      LocalizedStringResource(
        "\(value) snapshots", locale: locale, bundle: #bundle,
        comment: "A number of snapshots of the Music library, which were taken to date the plays.")
    case .times:
      LocalizedStringResource(
        "\(value) times", locale: locale, bundle: #bundle,
        comment:
          "A number of times, such as Back 3 times, or an album played through in order 3 times.")
    }
  }
}

extension FormatStyle where Self == CountFormatStyle {
  static var plays: Self { CountFormatStyle(noun: .plays) }
  static var songs: Self { CountFormatStyle(noun: .songs) }
  static var albums: Self { CountFormatStyle(noun: .albums) }
  static var artists: Self { CountFormatStyle(noun: .artists) }
  static var newArtists: Self { CountFormatStyle(noun: .newArtists) }
  static var days: Self { CountFormatStyle(noun: .days) }
  static var years: Self { CountFormatStyle(noun: .years) }
  static var halfYears: Self { CountFormatStyle(noun: .halfYears) }
  static var months: Self { CountFormatStyle(noun: .months) }
  static var snapshots: Self { CountFormatStyle(noun: .snapshots) }
  static var times: Self { CountFormatStyle(noun: .times) }
}

/// A length of music in whole days and hours, in a locale: "3 days, 4 hours".
///
///     year.duration.formatted(.musicTime)
struct MusicTimeFormatStyle: FormatStyle {
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  /// - Parameter milliseconds: The length of the music.
  func format(_ milliseconds: Int) -> String {
    Duration.milliseconds(milliseconds).formatted(
      .units(
        allowed: [.days, .hours], width: .wide, fractionalPart: .hide(rounded: .towardZero)
      ).locale(locale))
  }
}

extension FormatStyle where Self == MusicTimeFormatStyle {
  static var musicTime: Self { MusicTimeFormatStyle() }
}

/// A play time in whole days, hours and minutes, short, in a locale: "33 days, 8 hr, 9 min". A unit
/// that is 0 is left out, so "3 hr, 8 min".
///
///     totals.playTime.formatted(.playTime.locale(locale))
struct PlayTimeFormatStyle: FormatStyle {
  var locale: Locale = .current

  func locale(_ locale: Locale) -> Self {
    var style = self
    style.locale = locale
    return style
  }

  /// - Parameter milliseconds: The length of the plays.
  func format(_ milliseconds: Int) -> String {
    Duration.milliseconds(milliseconds).formatted(
      .units(
        allowed: [.days, .hours, .minutes], width: .abbreviated,
        fractionalPart: .hide(rounded: .towardZero)
      ).locale(locale))
  }
}

extension FormatStyle where Self == PlayTimeFormatStyle {
  static var playTime: Self { PlayTimeFormatStyle() }
}

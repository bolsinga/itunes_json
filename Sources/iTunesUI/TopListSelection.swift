//
//  TopListSelection.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// What the top list shows: a subject, what it is ranked by, a period, whether only the songs of
/// that year count, and how many. It is built from what `@SceneStorage` keeps, so any value can be
/// one that no longer fits.
struct TopListSelection: Hashable, Sendable {
  static let limits = [10, 25, 50, 100]
  static let defaultLimit = 25

  var subject: RankingSubject
  /// Only albums are ranked by the times they were played through.
  var measure: TopMeasure
  /// 0 is all time, and any other value is a year.
  var year: Int
  /// Whether only the plays of the songs from the year count, their Year in Music, so the list is
  /// the year's music by its plays that year. It is asked for only with a year, and not for the
  /// albums played through, which the listening history counts without the songs' years.
  var sameYear: Bool
  var limit: Int

  /// A measure that the subject cannot be ranked by is plays.
  init(
    subject: RankingSubject, measure: TopMeasure = .plays, year: Int, sameYear: Bool = false,
    limit: Int
  ) {
    self.subject = subject
    self.measure = TopMeasure.measures(of: subject).contains(measure) ? measure : .plays
    self.year = year
    self.sameYear = sameYear
    self.limit = limit
  }

  /// The stored values. A subject or measure that is not one, and a limit that is not offered, are
  /// replaced. A measure stored as `RankingMeasure`'s raw value is the same one.
  init(
    subject: String, measure: String = TopMeasure.plays.rawValue, year: Int,
    sameYear: Bool = false, limit: Int
  ) {
    self.init(
      subject: RankingSubject(rawValue: subject) ?? .artist,
      measure: TopMeasure(rawValue: measure) ?? .plays, year: max(year, 0), sameYear: sameYear,
      limit: Self.limits.contains(limit) ? limit : Self.defaultLimit)
  }

  var period: PlayPeriod { year == 0 ? .allTime : .year(year) }

  /// Whether the choice of only the songs of the year applies: there is a year, and the measure
  /// is not the albums played through.
  var offersSameYear: Bool { year != 0 && measure.ranking != nil }

  /// The year of the songs whose plays count, or nil for every song.
  var released: Int? { sameYear && offersSameYear ? year : nil }

  /// The same selection, for all time if its year is not one with plays.
  func valid(in years: [Int]) -> TopListSelection {
    var result = self
    if year != 0, !years.contains(year) { result.year = 0 }
    return result
  }

  /// The years the period picker offers, newest first. A stored year stays in them until the years
  /// are read, or when it has no plays, so that the picker always has a tag for its selection.
  static func yearOptions(_ years: [Int], including year: Int) -> [Int] {
    var options = years
    if year != 0 && !years.contains(year) { options.append(year) }
    return options.sorted(by: >)
  }

  /// For example "Top 25 artists of 2024", "Top 10 songs of all time", "Top 10 songs by play time
  /// of 2024", or "Top 10 albums played through of 2024", in the words of `locale`.
  func title(locale: Locale = .current) -> String {
    let year = String(year)
    let allTime = self.year == 0
    if let ranking = measure.ranking, released != nil {
      return sameYearTitle(ranking: ranking, year: year, locale: locale)
    }
    guard let ranking = measure.ranking else {
      return allTime
        ? String(
          localized: LocalizedStringResource(
            "Top \(limit) albums played through of all time", locale: locale, bundle: #bundle,
            comment:
              "The title of a list of the albums played through in order the most times, of all time. The variable is how many are in the list."
          ))
        : String(
          localized: LocalizedStringResource(
            "Top \(limit) albums played through of \(year)", locale: locale, bundle: #bundle,
            comment:
              "The title of a list of the albums played through in order the most times, of a year. The first variable is how many are in the list; the second is a year."
          ))
    }
    return switch (subject, ranking, allTime) {
    case (.artist, .plays, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played artists of all time. The variable is how many are in the list."
        ))
    case (.artist, .plays, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played artists of a year. The first variable is how many are in the list; the second is a year."
        ))
    case (.artist, .playTime, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists by play time of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played artists by how long they were played of all time. The variable is how many are in the list."
        ))
    case (.artist, .playTime, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists by play time of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played artists by how long they were played of a year. The first variable is how many are in the list; the second is a year."
        ))
    case (.album, .plays, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played albums of all time. The variable is how many are in the list."
        ))
    case (.album, .plays, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played albums of a year. The first variable is how many are in the list; the second is a year."
        ))
    case (.album, .playTime, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums by play time of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played albums by how long they were played of all time. The variable is how many are in the list."
        ))
    case (.album, .playTime, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums by play time of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played albums by how long they were played of a year. The first variable is how many are in the list; the second is a year."
        ))
    case (.song, .plays, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played songs of all time. The variable is how many are in the list."
        ))
    case (.song, .plays, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played songs of a year. The first variable is how many are in the list; the second is a year."
        ))
    case (.song, .playTime, true):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs by play time of all time", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played songs by how long they were played of all time. The variable is how many are in the list."
        ))
    case (.song, .playTime, false):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs by play time of \(year)", locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the most played songs by how long they were played of a year. The first variable is how many are in the list; the second is a year."
        ))
    }
  }

  /// For example "Top 25 albums of 2026, only songs from that year".
  private func sameYearTitle(ranking: RankingMeasure, year: String, locale: Locale) -> String {
    switch (subject, ranking) {
    case (.artist, .plays):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists of \(year), only songs from that year", locale: locale,
          bundle: #bundle,
          comment:
            "The title of a list of the most played artists of a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    case (.artist, .playTime):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) artists by play time of \(year), only songs from that year",
          locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the artists played the longest in a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    case (.album, .plays):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums of \(year), only songs from that year", locale: locale,
          bundle: #bundle,
          comment:
            "The title of a list of the most played albums of a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    case (.album, .playTime):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) albums by play time of \(year), only songs from that year",
          locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the albums played the longest in a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    case (.song, .plays):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs of \(year), only songs from that year", locale: locale,
          bundle: #bundle,
          comment:
            "The title of a list of the most played songs of a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    case (.song, .playTime):
      String(
        localized: LocalizedStringResource(
          "Top \(limit) songs by play time of \(year), only songs from that year",
          locale: locale, bundle: #bundle,
          comment:
            "The title of a list of the songs played the longest in a year, counting only the songs whose year is that year. The first variable is how many are in the list; the second is a year."
        ))
    }
  }
}

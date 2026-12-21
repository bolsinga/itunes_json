//
//  TopListSelection.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// What the top list shows: a subject, a period and how many. It is built from what `@SceneStorage`
/// keeps, so any value can be one that no longer fits.
public struct TopListSelection: Hashable, Sendable {
  public static let limits = [10, 25, 50, 100]
  public static let defaultLimit = 25

  public var subject: RankingSubject
  public var measure: RankingMeasure
  /// 0 is all time, and any other value is a year.
  public var year: Int
  public var limit: Int

  public init(
    subject: RankingSubject, measure: RankingMeasure = .plays, year: Int, limit: Int
  ) {
    self.subject = subject
    self.measure = measure
    self.year = year
    self.limit = limit
  }

  /// The stored values. A subject or measure that is not one, and a limit that is not offered, are
  /// replaced.
  public init(
    subject: String, measure: String = RankingMeasure.plays.rawValue, year: Int, limit: Int
  ) {
    self.init(
      subject: RankingSubject(rawValue: subject) ?? .artist,
      measure: RankingMeasure(rawValue: measure) ?? .plays, year: max(year, 0),
      limit: Self.limits.contains(limit) ? limit : Self.defaultLimit)
  }

  public var period: PlayPeriod { year == 0 ? .allTime : .year(year) }

  /// The same selection, for all time if its year is not one with plays.
  public func valid(in years: [Int]) -> TopListSelection {
    var result = self
    if year != 0, !years.contains(year) { result.year = 0 }
    return result
  }

  /// The years the period picker offers, newest first. A stored year stays in them until the years
  /// are read, or when it has no plays, so that the picker always has a tag for its selection.
  public static func yearOptions(_ years: [Int], including year: Int) -> [Int] {
    var options = years
    if year != 0 && !years.contains(year) { options.append(year) }
    return options.sorted(by: >)
  }

  /// For example "Top 25 artists of 2024", "Top 10 songs of all time", or "Top 10 songs by play time
  /// of 2024", in the words of `locale`.
  public func title(locale: Locale = .current) -> String {
    let year = String(year)
    let allTime = self.year == 0
    return switch (subject, measure, allTime) {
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
}

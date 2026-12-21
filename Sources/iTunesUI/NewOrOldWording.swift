//
//  NewOrOldWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The parts of the plays of a year, by when their songs were added.
enum AddedPart: CaseIterable {
  case thatYear
  case yearBefore
  case earlier

  /// The plays of the part in a year.
  func plays(of year: YearPlaysByAdded) -> Int {
    switch self {
    case .thatYear: year.addedThatYear
    case .yearBefore: year.addedYearBefore
    case .earlier: year.addedEarlier
    }
  }
}

/// The words of New music or old favorites (RFC 0008, Step 7). Each is in `locale`, which a view
/// gives from its environment, and the Markdown from its own.
enum NewOrOldWording {
  static func title(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "New music or old favorites", locale: locale, bundle: #bundle,
        comment:
          "The title of the report of the plays of each year by when their songs were added to the library."
      ))
  }

  /// The name of a part, in the legend: "Added that year", "Added the year before" or "Added
  /// earlier".
  static func name(of part: AddedPart, locale: Locale = .current) -> String {
    switch part {
    case .thatYear:
      String(
        localized: LocalizedStringResource(
          "Added that year", locale: locale, bundle: #bundle,
          comment:
            "The legend of the plays of songs added to the library in the year they were played."
        ))
    case .yearBefore:
      String(
        localized: LocalizedStringResource(
          "Added the year before", locale: locale, bundle: #bundle,
          comment:
            "The legend of the plays of songs added to the library in the year before they were played."
        ))
    case .earlier:
      String(
        localized: LocalizedStringResource(
          "Added earlier", locale: locale, bundle: #bundle,
          comment:
            "The legend of the plays of songs added to the library before the year before they were played."
        ))
    }
  }

  private static func percent(_ share: Double, locale: Locale) -> String {
    share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
  }

  /// "30% added that year", a line of the tooltip of a year.
  private static func share(_ share: Double, of part: AddedPart, locale: Locale) -> String {
    let percent = percent(share, locale: locale)
    return switch part {
    case .thatYear:
      String(
        localized: LocalizedStringResource(
          "\(percent) added that year", locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of a year of songs added that year. The variable is a percentage."
        ))
    case .yearBefore:
      String(
        localized: LocalizedStringResource(
          "\(percent) added the year before", locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of a year of songs added the year before. The variable is a percentage."
        ))
    case .earlier:
      String(
        localized: LocalizedStringResource(
          "\(percent) added earlier", locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of a year of songs added before the year before. The variable is a percentage."
        ))
    }
  }

  /// What VoiceOver reads for a part of a bar: "120 plays of songs added that year".
  static func value(of part: AddedPart, in year: YearPlaysByAdded, locale: Locale = .current)
    -> String
  {
    let plays = part.plays(of: year).formatted(.plays.locale(locale))
    return switch part {
    case .thatYear:
      String(
        localized: LocalizedStringResource(
          "\(plays) of songs added that year", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a part of a bar. The variable is a number of plays, such as 120 plays."
        ))
    case .yearBefore:
      String(
        localized: LocalizedStringResource(
          "\(plays) of songs added the year before", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a part of a bar. The variable is a number of plays, such as 120 plays."
        ))
    case .earlier:
      String(
        localized: LocalizedStringResource(
          "\(plays) of songs added earlier", locale: locale, bundle: #bundle,
          comment:
            "What VoiceOver reads for a part of a bar. The variable is a number of plays, such as 120 plays."
        ))
    }
  }

  /// "30% added that year, 20% the year before, 50% earlier", or nil when the year has no plays
  /// that are counted.
  static func details(of year: YearPlaysByAdded, locale: Locale = .current) -> String? {
    guard let shares = year.shares else { return nil }
    let thatYear = percent(shares.thatYear, locale: locale)
    let yearBefore = percent(shares.yearBefore, locale: locale)
    let earlier = percent(shares.earlier, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "\(thatYear) added that year, \(yearBefore) the year before, \(earlier) earlier",
        locale: locale, bundle: #bundle,
        comment:
          "The shares of the plays of a year by when their songs were added to the library. The variables are percentages."
      ))
  }

  /// "In 2025, 30% of your plays were of music added that year.", of the newest year that has
  /// plays that are counted, or nil when none has.
  /// - Parameter partialYear: The year that is not over, which is said so.
  static func headline(_ years: [YearPlaysByAdded], partialYear: Int?, locale: Locale = .current)
    -> String?
  {
    guard let year = years.last(where: { $0.counted > 0 }), let shares = year.shares else {
      return nil
    }
    let percent = percent(shares.thatYear, locale: locale)
    let name = String(year.year)
    return year.year == partialYear
      ? String(
        localized: LocalizedStringResource(
          "So far in \(name), \(percent) of your plays are of music added this year.",
          locale: locale, bundle: #bundle,
          comment:
            "The share of the plays of this year of songs added this year. The first variable is a year; the second is a percentage."
        ))
      : String(
        localized: LocalizedStringResource(
          "In \(name), \(percent) of your plays were of music added that year.", locale: locale,
          bundle: #bundle,
          comment:
            "The share of the plays of a year of songs added that year. The first variable is a year; the second is a percentage."
        ))
  }

  /// What the pointer on the bar of a year says.
  static func tooltip(for key: String, in years: [YearPlaysByAdded], locale: Locale = .current)
    -> ChartTooltipContent?
  {
    guard let year = years.first(where: { String($0.year) == key }) else { return nil }
    var lines = [year.counted.formatted(.plays.locale(locale))]
    if let shares = year.shares {
      lines += [
        share(shares.thatYear, of: .thatYear, locale: locale),
        share(shares.yearBefore, of: .yearBefore, locale: locale),
        share(shares.earlier, of: .earlier, locale: locale),
      ]
    }
    return ChartTooltipContent(title: key, lines: lines)
  }

  /// What the chart does not say: the plays that are left out, and how a song's year is found.
  static func notes(undated: Int, noDateAdded: Int, locale: Locale = .current) -> [String] {
    var notes = [String]()
    if undated > 0 {
      let plays = undated.formatted(.plays.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out: \(plays) with no time.", locale: locale, bundle: #bundle,
            comment:
              "A note of the plays that are not counted. The variable is a number of plays, such as 120 plays."
          )))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    if noDateAdded > 0 {
      let plays = noDateAdded.formatted(.plays.locale(locale))
      notes.append(
        String(
          localized: LocalizedStringResource(
            "Left out: \(plays) of songs with no date added.", locale: locale, bundle: #bundle,
            comment:
              "A note of the plays that are not counted. The variable is a number of plays, such as 3 plays."
          )))
    }
    notes += [
      String(
        localized: LocalizedStringResource(
          "A song is added in the year it was first added, even when Music replaced it with another.",
          locale: locale, bundle: #bundle,
          comment:
            "A note under the chart of the plays by when their songs were added. Music is the name of the app."
        )),
      String(
        localized: LocalizedStringResource(
          "The plays start at the start of the history in the settings, and a song added before it counts as added earlier.",
          locale: locale, bundle: #bundle,
          comment: "A note under the chart of the plays by when their songs were added."
        )),
    ]
    return notes
  }
}

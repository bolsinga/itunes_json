//
//  ReportWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// Words that several reports share, in `locale`, which a view gives from its environment and the
/// Markdown from its own.
enum ReportWording {
  /// "Artists", "Albums" or "Songs", the choices of what a report shows.
  static func subjects(_ subject: RankingSubject, locale: Locale = .current) -> String {
    switch subject {
    case .artist:
      String(
        localized: LocalizedStringResource(
          "Artists", locale: locale, bundle: #bundle, comment: "A choice to show artists."))
    case .album:
      String(
        localized: LocalizedStringResource(
          "Albums", locale: locale, bundle: #bundle, comment: "A choice to show albums."))
    case .song:
      String(
        localized: LocalizedStringResource(
          "Songs", locale: locale, bundle: #bundle, comment: "A choice to show songs."))
    }
  }

  /// "Plays" or "Play Time", the choices of what a report ranks or charts by.
  static func measure(_ measure: RankingMeasure, locale: Locale = .current) -> String {
    switch measure {
    case .plays:
      String(
        localized: LocalizedStringResource(
          "Plays", locale: locale, bundle: #bundle,
          comment: "A choice to rank or chart by the times that songs were played."))
    case .playTime:
      String(
        localized: LocalizedStringResource(
          "Play Time", locale: locale, bundle: #bundle,
          comment: "A choice to rank or chart by how long songs were played."))
    }
  }

  /// The name of a month, as "December". A calendar that has no locale names a month "M12".
  static func monthName(_ month: Int, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return calendar.monthSymbols[month - 1]
  }

  /// The short name of a month, as "Dec".
  static func shortMonthName(_ month: Int, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return calendar.shortMonthSymbols[month - 1]
  }

  /// A month and a day of no year, as "December 6".
  static func monthAndDay(month: Int, day: Int, locale: Locale = .current) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let date = calendar.date(from: DateComponents(year: 2024, month: month, day: day)) ?? .now
    return date.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).month(.wide).day())
  }

  /// "so far", by a bar or a month that is not over.
  static func soFar(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "so far", locale: locale, bundle: #bundle,
        comment: "By a bar or a column of a period that is not over, which has the plays so far."))
  }

  /// "1,204 plays, so far", or the plays alone when the period is over.
  static func plays(_ plays: Int, soFar: Bool, locale: Locale = .current) -> String {
    let count = plays.formatted(.plays.locale(locale))
    guard soFar else { return count }
    return String(
      localized: LocalizedStringResource(
        "\(count), so far", locale: locale, bundle: #bundle,
        comment:
          "The plays of a period that is not over. The variable is a number of plays, such as 1,204 plays."
      ))
  }

  /// "1,100 dated + 300 estimated", the parts of the plays of a period with the estimate.
  /// - Parameter fractionDigits: The most digits the estimate has after the decimal point, for a
  ///   period as short as a day, whose estimate is often less than one play.
  static func datedAndEstimated(
    dated: Int, estimated: Double, fractionDigits: Int = 0, locale: Locale = .current
  ) -> String {
    let dated = dated.formatted(.number.locale(locale))
    let estimated =
      fractionDigits == 0
      ? Int(estimated.rounded()).formatted(.number.locale(locale))
      : estimated.formatted(
        .number.precision(.fractionLength(0...fractionDigits)).locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(dated) dated + \(estimated) estimated", locale: locale, bundle: #bundle,
        comment:
          "The plays that have a date and the plays that are estimated. The variables are numbers of plays."
      ))
  }

  /// "Play time: 3 days, 4 hours".
  static func playTime(_ time: String, locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Play time: \(time)", locale: locale, bundle: #bundle,
        comment: "A line of a tooltip. The variable is a length of time, such as 3 days, 4 hours."
      ))
  }

  /// "1,204 plays that have a date", what VoiceOver reads for the dated part of a bar.
  static func datedPlays(_ plays: Int, locale: Locale = .current) -> String {
    let count = plays.formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(count) that have a date", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the part of a bar of the plays that have a date. The variable is a number of plays, such as 1,204 plays."
      ))
  }

  /// "300 plays estimated", what VoiceOver reads for the estimated part of a bar.
  static func estimatedPlays(_ plays: Double, locale: Locale = .current) -> String {
    let count = Int(plays.rounded()).formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(count) estimated", locale: locale, bundle: #bundle,
        comment:
          "What VoiceOver reads for the part of a bar of the plays that are estimated. The variable is a number of plays, such as 300 plays."
      ))
  }

  /// "Artist — Album", the artist of an album or the artist and album of a song, or nil.
  static func detail(artist: String?, album: String?, locale: Locale = .current) -> String? {
    switch (artist, album) {
    case (let artist?, let album?):
      String(
        localized: LocalizedStringResource(
          "\(artist) — \(album)", locale: locale, bundle: #bundle,
          comment:
            "The artist and the album of a song. The first variable is the artist; the second is the album."
        ))
    case (let artist?, nil): artist
    case (nil, let album?): album
    case (nil, nil): nil
    }
  }

  /// "Title (Artist — Album)", or the title alone, in the Markdown.
  static func name(_ title: String, artist: String?, album: String?, locale: Locale = .current)
    -> String
  {
    guard let detail = detail(artist: artist, album: album, locale: locale) else { return title }
    return String(
      localized: LocalizedStringResource(
        "\(title) (\(detail))", locale: locale, bundle: #bundle,
        comment:
          "A name and what it is of in a table or list, such as a song and its artist and album. The first variable is the name; the second is what it is of."
      ))
  }

  /// "Place 3 in 2024, 120 plays", the place of an artist or album in a period.
  static func place(_ place: Int, in period: String, plays: Int, locale: Locale = .current)
    -> String
  {
    let count = plays.formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Place \(place) in \(period), \(count)", locale: locale, bundle: #bundle,
        comment:
          "The place of an artist or album among all of a period. The first variable is the place; the second is a year or a month; the third is a number of plays, such as 120 plays."
      ))
  }

  /// "2025 is not over.", of a year, a month or a day.
  static func notOver(_ period: String, locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "\(period) is not over.", locale: locale, bundle: #bundle,
        comment: "A note that a period is not over. The variable is a year, a month or a day."))
  }

  /// "1,204 plays have a time. 120 more are in no month: when a song is played more than once
  /// between two snapshots, Music keeps the time of only the last play."
  static func inNoMonth(dated: Int, undated: Int, locale: Locale = .current) -> String {
    let dated = dated.formatted(.plays.locale(locale))
    let undated = undated.formatted(.number.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(dated) have a time. \(undated) more are in no month: when a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "A note under the plays of the months of a year. The first variable is a number of plays, such as 1,204 plays; the second is a number."
      ))
  }

  /// Why some plays have no time: "When a song is played more than once between two snapshots, Music keeps the time of only the last play." It goes beside every note that counts such plays.
  static func timeOfLastPlay(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "When a song is played more than once between two snapshots, Music keeps the time of only the last play.",
        locale: locale, bundle: #bundle,
        comment:
          "Why some plays have no time. A snapshot is a copy of the library taken now and then. Music is the name of the app."
      ))
  }

  /// "Total", the heading of the plays of an item in the year.
  static func total(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "Total", locale: locale, bundle: #bundle,
        comment: "The heading of the column of the plays of an artist or album in the whole year."))
  }

  /// "All plays that month", the name of the row of the plays of all the items in a month.
  static func allPlays(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "All plays that month", locale: locale, bundle: #bundle,
        comment: "The name of the row of all the plays of each month, under the most played."))
  }

  /// "There are no plays with a time in the history that is shown."
  static func noPlaysWithTime(locale: Locale = .current) -> String {
    String(
      localized: LocalizedStringResource(
        "There are no plays with a time in the history that is shown.", locale: locale,
        bundle: #bundle, comment: "Why a report is empty."))
  }
}

/// The Copy and Export buttons of a report, for the actions that are given.
struct MarkdownButtons: View {
  let copy: (() -> Void)?
  let export: (() -> Void)?

  var body: some View {
    if let copy {
      Button(action: copy) {
        Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
      }
    }
    if let export {
      Button(action: export) {
        Text("Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
      }
    }
  }
}

/// What a report shows when the history has no plays with a time.
struct NoPlaysView: View {
  let systemImage: String
  @Environment(\.locale) private var locale

  var body: some View {
    ContentUnavailableView {
      Label {
        Text("No Plays", bundle: #bundle, comment: "The title shown when a report has no plays.")
      } icon: {
        Image(systemName: systemImage)
      }
    } description: {
      Text(ReportWording.noPlaysWithTime(locale: locale))
    }
  }
}

/// The labels of the values of the charts, which VoiceOver and Audio Graphs read.
enum ChartLabels {
  static let year = LocalizedStringResource(
    "Year", bundle: #bundle, comment: "The label of the years of a chart.")
  static let month = LocalizedStringResource(
    "Month", bundle: #bundle, comment: "The label of the months of a chart.")
  static let plays = LocalizedStringResource(
    "Plays", bundle: #bundle,
    comment: "The label of the axis of a chart of the times that songs were played.")
  static let hours = LocalizedStringResource(
    "Hours", bundle: #bundle, comment: "The label of the axis of a chart of the hours of play time."
  )
  static let snapshots = LocalizedStringResource(
    "Snapshots", bundle: #bundle,
    comment: "The label of the axis of a chart of how many snapshots were taken.")
  static let place = LocalizedStringResource(
    "Place", bundle: #bundle,
    comment: "The label of the axis of a chart of the places of artists or albums, 1 at the top.")
  static let period = LocalizedStringResource(
    "Period", bundle: #bundle, comment: "The label of the years or months of a chart of places.")
  static let name = LocalizedStringResource(
    "Name", bundle: #bundle, comment: "The label of the artists or albums of a chart.")
  static let start = LocalizedStringResource(
    "Start", bundle: #bundle, comment: "The label of the bottom of a bar of a chart.")
  static let dated = LocalizedStringResource(
    "Dated", bundle: #bundle,
    comment: "The label of the part of a bar of the plays that have a date.")
  static let estimated = LocalizedStringResource(
    "Estimated", bundle: #bundle,
    comment: "The label of the part of a bar of the plays that are estimated.")
}

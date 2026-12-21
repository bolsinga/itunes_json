//
//  AddedView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// What the Added report shows.
enum AddedShow: String, CaseIterable {
  case years
  case months
  case calendar
  case onThisDate

  var name: LocalizedStringResource {
    switch self {
    case .years:
      LocalizedStringResource(
        "Years", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added each year.")
    case .months:
      LocalizedStringResource(
        "Months", bundle: #bundle,
        comment:
          "A choice of the report of the songs added: the songs added in each month of a year."
      )
    case .calendar:
      LocalizedStringResource(
        "Calendar", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added on each day of a year."
      )
    case .onThisDate:
      LocalizedStringResource(
        "On This Date", bundle: #bundle,
        comment:
          "A choice of the report of the songs added: the songs added on a date in each year."
      )
    }
  }
}

/// The songs added to the library over time (RFC 0008, Step 7). It is of the whole history,
/// whatever the start of the plays in the settings is.
public struct AddedView: View {
  /// A change of the archive, of the time zone, of what is shown, of the year of the months or of
  /// the calendar, or of the date reads again.
  private struct LoadID: Hashable {
    let timeZone: TimeZone
    let counts: ArchiveCounts?
    let show: AddedShow
    let monthsYear: Int
    let year: Int
    let month: Int
    let day: Int
  }

  /// The start of the plays is for the whole app. Only its time zone is used here.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`, and it is stored as its raw value.
  @SceneStorage("added.show") private var show = AddedShow.years.rawValue
  /// The year of the calendar, per window. 0 is the newest year that songs were added in.
  /// The year of the months, per window. 0 is the newest year that songs were added in.
  @SceneStorage("added.months.year") private var monthsYear = 0
  @SceneStorage("added.calendar.year") private var calendarYear = 0
  /// The date, per window. 0 is today, which is the date until one is chosen.
  @SceneStorage("added.onThisDate.month") private var month = 0
  @SceneStorage("added.onThisDate.day") private var day = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  /// The color of the songs added, unless another is given. It is not the color of the plays, so
  /// the report is not taken for one of them.
  public static let defaultColor = Color.green

  @State private var model: AddedModel
  @State private var monthsModel: AddedMonthsModel
  @State private var calendarModel: AddedCalendarModel
  @State private var dateModel: AddedOnThisDateModel
  private let counts: ArchiveCounts?
  private let color: Color

  /// - Parameter color: The color of the songs added.
  public init(
    history: ListeningHistoryStore, counts: ArchiveCounts? = nil,
    color: Color = AddedView.defaultColor
  ) {
    _model = State(initialValue: AddedModel(store: history))
    _monthsModel = State(initialValue: AddedMonthsModel(store: history))
    _calendarModel = State(initialValue: AddedCalendarModel(store: history))
    _dateModel = State(initialValue: AddedOnThisDateModel(store: history))
    self.counts = counts
    self.color = color
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shown: AddedShow { AddedShow(rawValue: show) ?? .years }

  /// The date that is shown: what is stored if it is a date, and today's month or day if not.
  private var date: OnThisDate {
    OnThisDate(month: month, day: day, in: policy.timeZone)
  }

  public var body: some View {
    let show = $show.showing { AddedShow.validRaw($0, fallback: .years) }
    let copy = copyMarkdown.map { action in { action.perform(markdown) } }
    let export = exportMarkdown.map { action in { action.perform(markdown) } }
    Group {
      switch shown {
      case .years:
        AddedContent(
          years: model.years, soFar: model.soFar, gone: model.gone, measure: model.measure,
          failure: model.failure,
          show: show, copy: copy, export: export, color: color)
      case .months:
        AddedMonthsContent(
          months: monthsModel.months, years: monthsModel.years, failure: monthsModel.failure,
          timeZone: policy.timeZone, show: show,
          selectedYear: $monthsYear.showing { [years = monthsModel.years] in
            years.contains($0) ? $0 : (years.last ?? 0)
          },
          copy: copy, export: export, color: color)
      case .calendar:
        AddedCalendarContent(
          calendar: calendarModel.calendar, years: calendarModel.years,
          failure: calendarModel.failure, timeZone: policy.timeZone, show: show,
          selectedYear: $calendarYear.showing { [years = calendarModel.years] in
            years.contains($0) ? $0 : (years.last ?? 0)
          },
          copy: copy, export: export, color: color)
      case .onThisDate:
        AddedOnThisDateContent(
          date: date, years: dateModel.years, anyAdded: dateModel.anyAdded,
          failure: dateModel.failure, show: show,
          month: $month.showing { OnThisDate(month: $0, day: day, in: policy.timeZone).month },
          day: $day.showing { OnThisDate(month: month, day: $0, in: policy.timeZone).day },
          copy: copy, export: export)
      }
    }
    .task(
      id: LoadID(
        timeZone: policy.timeZone, counts: counts, show: shown, monthsYear: monthsYear,
        year: calendarYear,
        month: date.month, day: date.day)
    ) {
      switch shown {
      case .years: await model.load(policy: policy, counts: counts)
      case .months:
        await monthsModel.load(policy: policy, counts: counts, year: monthsYear)
      case .calendar:
        await calendarModel.load(policy: policy, counts: counts, year: calendarYear)
      case .onThisDate:
        await dateModel.load(policy: policy, counts: counts, month: date.month, day: date.day)
      }
    }
  }

  private var markdown: String {
    switch shown {
    case .years:
      AddedMarkdown(locale: locale).format(
        AddedMarkdown.Input(years: model.years, soFar: model.soFar, gone: model.gone))
    case .months:
      monthsModel.months.map {
        AddedMonthsMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
      } ?? ""
    case .calendar:
      calendarModel.calendar.map {
        AddedCalendarMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
      } ?? ""
    case .onThisDate:
      AddedOnThisDateMarkdown(date: date, locale: locale).format(dateModel.years)
    }
  }
}

/// The controls and the chart, from values only.
struct AddedContent: View {
  let years: [YearAdditions]
  let soFar: AdditionsSoFar?
  /// The songs counted that are no longer in the library.
  var gone = 0
  /// The measure of the history shown, which the words come from, and nil until one is shown.
  let measure: ListeningMeasure?
  let failure: String?
  /// The raw value of an `AddedShow`.
  @Binding var show: String
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var color = AddedView.defaultColor

  @Environment(\.locale) private var locale

  private var words: ListeningWording {
    ListeningWording(measure: measure ?? .additions, locale: locale)
  }

  /// At most about 8 labels on the axis, so the years of a long history do not run into each other.
  static func labelledYears(_ years: [YearAdditions]) -> [String] {
    let step = max(1, (years.count + 7) / 8)
    return years.enumerated().filter { $0.offset % step == 0 }.map { String($0.element.year) }
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        AddedShowPicker(show: $show)
        if let copy, !years.isEmpty {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, !years.isEmpty {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if years.isEmpty {
        if failure == nil {
          NoSongsAddedView()
        }
      } else {
        report
      }
    }
  }

  /// The name of the axis of the years.
  private var yearLabel: String {
    String(
      localized: LocalizedStringResource(
        "Year", locale: locale, bundle: #bundle,
        comment: "The name of the axis of the years of a chart."))
  }

  /// The years whose bars are cut, oldest first.
  private var cutYears: [YearAdditions] {
    guard let scale = AddedScale(years) else { return [] }
    return years.filter { scale.cut.contains($0.year) }
  }

  private var chart: some View {
    AddedBarChart(
      periods: years, axisName: yearLabel, key: { String($0.year) },
      axisKeys: Self.labelledYears(years), axisLabel: { $0 },
      tooltip: { [years, locale] in AddedWording.tooltip(for: $0, in: years, locale: locale) },
      color: color)
  }

  private var report: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(words.eachYear).font(.headline)
      if let soFar {
        Text(AddedWording.soFar(soFar, locale: locale)).font(.callout)
      }
      chart
      if years.contains(where: { $0.bulkSongs > 0 }) {
        HStack(spacing: 8) {
          DottedSwatch(color: color).frame(width: 14, height: 14).accessibilityHidden(true)
          Text(AddedWording.bulkLegend(locale: locale))
        }
        .font(.caption)
      }
      List(years.reversed()) { year in
        HStack(alignment: .firstTextBaseline) {
          Text(String(year.year)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            Text(words.count(year.songs))
            Text(AddedWording.details(of: year, locale: locale))
              .font(.caption).foregroundStyle(.secondary)
            if let bulk = AddedWording.bulk(of: year, locale: locale) {
              Text(bulk).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        if let note = AddedWording.cutNote(cutYears, first: years.first?.year, locale: locale) {
          Text(note)
        }
        ForEach(AddedWording.notes(gone: gone, locale: locale), id: \.self) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

/// The picker of what the Added report shows, which is hidden while there is only one thing.
struct AddedShowPicker: View {
  /// The raw value of an `AddedShow`.
  @Binding var show: String

  var body: some View {
    if AddedShow.allCases.count > 1 {
      Picker(selection: $show) {
        ForEach(AddedShow.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
      } label: {
        Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
      }
      .fixedSize()
    }
  }
}

/// What the Added report shows when the archive has no songs with a date added.
struct NoSongsAddedView: View {
  var body: some View {
    ContentUnavailableView {
      Label {
        Text(
          "No Songs Added", bundle: #bundle,
          comment: "The title shown when the archive has no songs added.")
      } icon: {
        Image(systemName: "music.note.list")
      }
    } description: {
      Text(
        "The archive has no songs with a date added.", bundle: #bundle,
        comment: "Why the report of the songs added is empty.")
    }
  }
}

private let sampleYears = [
  YearAdditions(
    year: 2003, songs: 4_129, albums: 352, newArtists: 210, duration: 1_000_000_000,
    bulkSongs: 4_129, bulkDays: 2),
  YearAdditions(
    year: 2004, songs: 2_731, albums: 230, newArtists: 120, duration: 640_000_000,
    bulkSongs: 2_034, bulkDays: 12),
  YearAdditions(year: 2005, songs: 0, albums: 0, newArtists: 0, duration: 0),
  YearAdditions(year: 2006, songs: 812, albums: 70, newArtists: 31, duration: 190_000_000),
  YearAdditions(year: 2007, songs: 1_204, albums: 96, newArtists: 31, duration: 274_000_000),
]

#Preview("Added each year") {
  AddedContent(
    years: sampleYears, soFar: AdditionsSoFar(year: 2007, songs: 140, lastYearSongs: 210),
    gone: 312, measure: .additions, failure: nil, show: .constant("years"), copy: {}, export: {}
  )
  .padding()
}

#Preview("Nothing added") {
  AddedContent(
    years: [], soFar: nil, measure: .additions, failure: nil, show: .constant("years"),
    copy: nil, export: nil)
}

#Preview("Another color") {
  AddedContent(
    years: sampleYears, soFar: nil, measure: .additions, failure: nil, show: .constant("years"),
    copy: nil, export: nil, color: .teal
  )
  .padding()
}

#Preview("Bulk not cut") {
  AddedContent(
    years: [
      YearAdditions(
        year: 2010, songs: 900, albums: 70, newArtists: 20, duration: 200_000_000, bulkSongs: 300,
        bulkDays: 1),
      YearAdditions(year: 2011, songs: 700, albums: 60, newArtists: 15, duration: 150_000_000),
    ], soFar: nil, measure: .additions, failure: nil, show: .constant("years"), copy: nil,
    export: nil
  )
  .padding()
}

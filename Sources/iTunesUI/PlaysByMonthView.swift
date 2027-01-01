//
//  PlaysByMonthView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI
import iTunesArchive

/// The plays of a year, month by month (RFC 0008, Step 1): the dated ones, and when the settings
/// ask for it, an estimate of the others (Step 2). Or the typical year of all of them: how far each
/// month of the year is from the trend (Step 3). Or the levels that the plays a month fall into, and
/// where they change ("Change points").
struct PlaysByMonthView: View {
  /// A change of the start, of the archive or of the year reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let year: Int
    let estimate: Bool
  }

  /// A change of the year shown or of the archive reads the totals again.
  private struct TotalsID: Hashable {
    let year: Int
    let counts: ArchiveCounts?
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// Whether the plays that have no time are estimated, which the settings of the app choose.
  @AppStorage(ListeningSettings.estimatePlaysKey) private var estimatePlays = ListeningSettings
    .defaultEstimatePlays
  /// These are per window, so they are `@SceneStorage`. What is shown is stored as its raw value.
  @SceneStorage("playsByMonth.year") private var year = 0
  @SceneStorage("playsByMonth.shown") private var shown = ByMonthPicker.Shown.year.rawValue

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: PlaysByMonthModel
  @State private var totals: MonthTotalsModel
  @State private var typicalYear: SeasonalityModel
  @State private var levels: LevelsModel
  private let counts: ArchiveCounts?

  init(reader: any ArchiveReading, history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: PlaysByMonthModel(store: history))
    _totals = State(initialValue: MonthTotalsModel(reader: reader))
    _typicalYear = State(initialValue: SeasonalityModel(store: history))
    _levels = State(initialValue: LevelsModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownView: ByMonthPicker.Shown { ByMonthPicker.valid(shown) }

  var body: some View {
    let selectedShown = $shown.showing { ByMonthPicker.valid($0).rawValue }
    switch shownView {
    case .year:
      PlaysByMonthContent(
        year: model.year, years: model.years, busiestMonth: model.busiestMonth,
        totals: totals.totals.flatMap { $0.year.year == model.year?.year ? $0 : nil },
        failure: model.failure ?? totals.failure, timeZone: policy.timeZone,
        selectedShown: selectedShown,
        selectedYear: $year.showing { [years = model.years] in
          years.contains($0) ? $0 : (years.last ?? 0)
        },
        copy: copyMarkdown.map { action in { action.perform(markdown) } },
        export: exportMarkdown.map { action in { action.perform(markdown) } }
      )
      .task(id: LoadID(policy: policy, counts: counts, year: year, estimate: estimatePlays)) {
        await model.load(policy: policy, counts: counts, year: year, estimate: estimatePlays)
      }
      // The totals are of the year that the chart shows, which is read again when the archive
      // changes.
      .task(id: TotalsID(year: model.year?.year ?? 0, counts: counts)) {
        await totals.load(year: model.year?.year ?? 0)
      }
    case .typicalYear:
      // The typical year has the estimate whatever the settings say, so a change of it does not read
      // them again.
      SeasonalityContent(
        seasonality: typicalYear.seasonality, failure: typicalYear.failure,
        timeZone: policy.timeZone,
        selectedShown: selectedShown,
        copy: copyMarkdown.map { action in { action.perform(typicalYearMarkdown) } },
        export: exportMarkdown.map { action in { action.perform(typicalYearMarkdown) } }
      )
      .task(id: ListeningHistoryStore.Source(policy: policy, counts: counts)) {
        await typicalYear.load(policy: policy, counts: counts)
      }
    case .levels:
      // The levels have the estimate whatever the settings say, as the typical year does.
      LevelsContent(
        levels: levels.levels, failure: levels.failure, timeZone: policy.timeZone,
        selectedShown: selectedShown,
        copy: copyMarkdown.map { action in { action.perform(levelsMarkdown) } },
        export: exportMarkdown.map { action in { action.perform(levelsMarkdown) } }
      )
      .task(id: ListeningHistoryStore.Source(policy: policy, counts: counts)) {
        await levels.load(policy: policy, counts: counts)
      }
    }
  }

  private var markdown: String {
    model.year.map {
      MonthsMarkdown(locale: locale, totals: totals.totals).format($0)
    } ?? ""
  }

  private var levelsMarkdown: String {
    levels.levels.map { LevelsMarkdown(timeZone: policy.timeZone, locale: locale).format($0) } ?? ""
  }

  private var typicalYearMarkdown: String {
    typicalYear.seasonality.map {
      SeasonalityMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

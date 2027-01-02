//
//  SummaryView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import SwiftUI
import iTunesArchive

/// The plays of all time, a year or a month: the totals, the albums played through in order, and
/// the most played albums, artists and, for a year, albums of that year. `tunes report` prints the
/// same in English.
struct SummaryView: View {
  /// A change of the archive, of the start or of the selection reads the summary again.
  private struct LoadID: Hashable {
    let selection: SummarySelection
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history that the albums played through are found in is for the whole app,
  /// and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`.
  @SceneStorage("summary.year") private var year = 0
  @SceneStorage("summary.month") private var month = 0
  @SceneStorage("summary.top") private var top = TopListSelection.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: SummaryModel
  /// The counts of the archive when the summary was asked for. A change of them reads it again.
  private let counts: ArchiveCounts?

  init(reader: any ArchiveReading, history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: SummaryModel(reader: reader, history: history))
    self.counts = counts
  }

  private var selection: SummarySelection {
    SummarySelection(year: year, month: month, top: top)
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    SummaryContent(
      years: model.years, summary: model.summary, timeZone: policy.timeZone,
      failure: model.failure, year: $year, month: $month,
      top: $top.showing {
        TopListSelection.limits.contains($0) ? $0 : TopListSelection.defaultLimit
      },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(selection: selection, policy: policy, counts: counts)) {
      let valid = await model.load(selection, policy: policy, counts: counts)
      // A year that was stored and has no plays is not kept, nor a month of no year.
      if valid.year != year { year = valid.year }
      if valid.month != month { month = valid.month }
    }
  }

  private var markdown: String {
    model.summary?.markdown(SummaryWording(timeZone: policy.timeZone, locale: locale)) ?? ""
  }
}

/// The controls, the totals and the tables, from values only.
struct SummaryContent: View {
  let years: [Int]
  let summary: ListeningSummary?
  let timeZone: TimeZone
  let failure: String?
  /// The year, or 0 for all time.
  @Binding var year: Int
  /// The month of the year, or 0 for the whole year.
  @Binding var month: Int
  @Binding var top: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  private var wording: SummaryWording { SummaryWording(timeZone: timeZone, locale: locale) }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $year) {
          Text("All Time", bundle: #bundle, comment: "A choice to show the whole history.").tag(0)
          ForEach(TopListSelection.yearOptions(years, including: year), id: \.self) {
            Text(String($0)).tag($0)
          }
        } label: {
          Text(
            "Period", bundle: #bundle,
            comment: "The label of the picker of the year of the list, or all time.")
        }
        Picker(selection: $month) {
          Text(
            "Whole Year", bundle: #bundle,
            comment: "A choice in the Summary report to show all the months of the year."
          )
          .tag(0)
          ForEach(1...12, id: \.self) {
            Text(ReportWording.monthName($0, locale: locale)).tag($0)
          }
        } label: {
          Text(
            "Month", bundle: #bundle,
            comment: "The label of the picker of the month of the Summary report.")
        }
        .disabled(year == 0)
        Picker(selection: $top) {
          ForEach(TopListSelection.limits, id: \.self) {
            Text($0.formatted(.number.locale(locale))).tag($0)
          }
        } label: {
          Text(
            "Top", bundle: #bundle, comment: "The label of the picker of how many are shown.")
        }
        MarkdownButtons(copy: copy, export: export)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let summary {
        List {
          Section {
            Text(wording.plays(summary.totals.plays))
            Text(wording.playTime(milliseconds: summary.totals.playTime))
            Text(wording.artists(summary.totals.artists))
            Text(
              wording.playedThrough(
                albums: summary.playedThroughAlbums, times: summary.playedThroughTimes,
                window: summary.playedThroughWindow, period: summary.period))
          } header: {
            Text(wording.title(of: summary.period))
          }
          ranking(wording.topAlbums, summary.albums, measure: .through)
          ranking(wording.topArtists, summary.artists, measure: .plays)
          if let released = summary.released, let year = summary.releasedYear {
            ranking(wording.topAlbums(from: year), released, measure: .through)
          }
        }
      }
    }
  }

  /// A section of the albums played through the most, or of the most played artists, or the words
  /// for none when it has none.
  private func ranking(_ title: String, _ items: [RankedItem], measure: TopMeasure) -> some View {
    Section {
      if items.isEmpty {
        Text(measure == .through ? wording.noAlbumsPlayedThrough : wording.noPlays)
          .foregroundStyle(.secondary)
      }
      // An album and an artist can have the same id, and the sections share one list, so a row is
      // known by all of its values.
      ForEach(items, id: \.self) { RankedItemRow(item: $0, measure: measure, inDays: true) }
    } header: {
      Text(title)
    }
  }
}

private func previewSummary(_ period: PlayPeriod) -> ListeningSummary {
  let start = Date(timeIntervalSince1970: 1_772_323_200)
  return ListeningSummary(
    totals: PeriodTotals(period: period, plays: 739, playTime: 185_640_000, artists: 79),
    playedThroughWindow: .days(DateInterval(start: start, duration: 31 * 86_400)),
    playedThroughAlbums: 55, playedThroughTimes: 61,
    albums: [
      RankedItem(id: 1, rank: 1, title: "Album", artist: "Artist", plays: 3),
      RankedItem(id: 2, rank: 2, title: "Mix", plays: 2),
    ],
    artists: [RankedItem(id: 1, rank: 1, title: "Artist", plays: 40, playTime: 11_280_000)],
    released: period == .allTime ? nil : [])
}

#Preview("A month") {
  SummaryContent(
    years: [2025, 2026], summary: previewSummary(.month(year: 2026, month: 3)), timeZone: .gmt,
    failure: nil, year: .constant(2026), month: .constant(3), top: .constant(10), copy: {},
    export: {})
}

#Preview("All time") {
  SummaryContent(
    years: [2025, 2026], summary: previewSummary(.allTime), timeZone: .gmt, failure: nil,
    year: .constant(0), month: .constant(0), top: .constant(10), copy: {}, export: {})
}

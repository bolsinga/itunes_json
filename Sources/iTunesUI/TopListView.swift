//
//  TopListView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesArchive

/// The most played artists, albums or songs of an archive, or the albums played through the most,
/// for all time or one year.
struct TopListView: View {
  /// A change of the archive, of the start or of the selection reads the list again.
  private struct LoadID: Hashable {
    let selection: TopListSelection
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
  }

  /// The start of the history that the albums played through are found in is for the whole app,
  /// and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`, and it is stored as plain values.
  @SceneStorage("topList.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("topList.measure") private var measure = TopMeasure.plays.rawValue
  @SceneStorage("topList.year") private var year = 0
  @SceneStorage("topList.sameYear") private var sameYear = false
  @SceneStorage("topList.limit") private var limit = TopListSelection.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: TopListModel
  /// The counts of the archive when the list was asked for. A change of them reads it again.
  private let counts: ArchiveCounts?

  init(reader: any ArchiveReading, history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: TopListModel(reader: reader, history: history))
    self.counts = counts
  }

  private var selection: TopListSelection {
    TopListSelection(
      subject: subject, measure: measure, year: year, sameYear: sameYear, limit: limit)
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  var body: some View {
    TopListContent(
      selection: selection, years: model.years, items: model.items,
      playedThroughDays: model.playedThroughDays, timeZone: policy.timeZone,
      failure: model.failure,
      subject: $subject.showing { RankingSubject.validRaw($0, fallback: .artist) },
      // A measure that the subject cannot be ranked by shows as plays, and is kept for when the
      // subject can again.
      measure: $measure.showing { [selection] _ in selection.measure.rawValue }, year: $year,
      sameYear: $sameYear,
      limit: $limit.showing {
        TopListSelection.limits.contains($0) ? $0 : TopListSelection.defaultLimit
      },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(selection: selection, policy: policy, counts: counts)) {
      let valid = await model.load(selection, policy: policy, counts: counts)
      // A year that was stored and has no plays is not kept.
      if valid.year != year { year = valid.year }
    }
  }

  private var markdown: String {
    model.items.formatted(
      .markdown(
        title: selection.title(locale: locale),
        note: model.playedThroughDays?.text(timeZone: policy.timeZone, locale: locale),
        playedThrough: selection.measure == .through, locale: locale))
  }
}

/// The controls and the list, from values only.
struct TopListContent: View {
  let selection: TopListSelection
  let years: [Int]
  let items: [RankedItem]
  /// The days that the albums played through cover, or nil for the other measures.
  let playedThroughDays: PlayedThroughDays?
  let timeZone: TimeZone
  let failure: String?
  @Binding var subject: String
  @Binding var measure: String
  @Binding var year: Int
  /// Whether only the songs from the year count.
  @Binding var sameYear: Bool
  @Binding var limit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $subject) {
          ForEach(RankingSubject.allCases, id: \.self) {
            Text(ReportWording.subjects($0, locale: locale)).tag($0.rawValue)
          }
        } label: {
          Text(
            "Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
        }
        Picker(selection: $measure) {
          ForEach(TopMeasure.measures(of: selection.subject), id: \.self) {
            Text(ReportWording.topMeasure($0, locale: locale)).tag($0.rawValue)
          }
        } label: {
          Text(
            "By", bundle: #bundle,
            comment: "The label of the picker of whether a report is by plays or by play time.")
        }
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
        Picker(selection: $limit) {
          ForEach(TopListSelection.limits, id: \.self) {
            Text($0.formatted(.number.locale(locale))).tag($0)
          }
        } label: {
          Text(
            "Top", bundle: #bundle, comment: "The label of the picker of how many are shown.")
        }
        MarkdownButtons(copy: copy, export: export)
      }
      Toggle(isOn: $sameYear) {
        Text(
          "Only Songs from That Year", bundle: #bundle,
          comment:
            "A choice to count only the plays of the songs whose year is the year of the list, such as the year's new music."
        )
      }
      .disabled(!selection.offersSameYear)
      .frame(maxWidth: .infinity, alignment: .leading)
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let playedThroughDays {
        Text(playedThroughDays.text(timeZone: timeZone, locale: locale))
          .font(.callout).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      List(items) { item in
        HStack {
          Text(item.rank.formatted(.number.locale(locale))).monospacedDigit()
            .foregroundStyle(.secondary)
          VStack(alignment: .leading) {
            Text(item.title)
            if let detail = ReportWording.detail(
              artist: item.artist, album: item.album, locale: locale)
            {
              Text(detail).font(.caption).foregroundStyle(.secondary)
            }
          }
          Spacer()
          VStack(alignment: .trailing) {
            let plays = Text(item.plays.formatted(.number.locale(locale)))
            let time = Text(item.formattedPlayTime(locale: locale))
            switch selection.measure {
            case .through:
              // The times the album was played through. Its songs' play time is not read.
              plays
            case .plays:
              plays
              time.font(.caption).foregroundStyle(.secondary)
            case .time:
              time
              plays.font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
      }
    }
  }
}

#Preview("Top songs") {
  TopListContent(
    selection: TopListSelection(subject: .song, year: 2024, limit: 25), years: [2023, 2024],
    items: [
      RankedItem(
        id: 1, rank: 1, title: "Song", artist: "Artist", album: "Album", plays: 120,
        playTime: 25_200_000),
      RankedItem(
        id: 2, rank: 2, title: "Other", artist: "Artist", album: "Album", plays: 80,
        playTime: 16_800_000),
    ], playedThroughDays: nil, timeZone: .gmt, failure: nil, subject: .constant("song"),
    measure: .constant("plays"), year: .constant(2024), sameYear: .constant(false),
    limit: .constant(25),
    copy: {}, export: {})
}

#Preview("Failed") {
  TopListContent(
    selection: TopListSelection(subject: .artist, year: 0, limit: 25), years: [], items: [],
    playedThroughDays: nil, timeZone: .gmt,
    failure: "The archive was left in the middle of an update.", subject: .constant("artist"),
    measure: .constant("plays"), year: .constant(0), sameYear: .constant(false),
    limit: .constant(25), copy: nil, export: nil)
}

#Preview("Albums played through") {
  let start = Date(timeIntervalSince1970: 1_767_225_600)
  TopListContent(
    selection: TopListSelection(subject: .album, measure: .through, year: 2026, limit: 10),
    years: [2025, 2026],
    items: [
      RankedItem(id: 1, rank: 1, title: "Album", artist: "Artist", plays: 17),
      RankedItem(id: 2, rank: 2, title: "Mix", plays: 12),
    ],
    playedThroughDays: .days(DateInterval(start: start, duration: 358 * 86_400)), timeZone: .gmt,
    failure: nil, subject: .constant("album"), measure: .constant("through"),
    year: .constant(2026), sameYear: .constant(false), limit: .constant(10), copy: {}, export: {})
}

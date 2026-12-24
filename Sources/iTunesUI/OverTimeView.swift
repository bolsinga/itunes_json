//
//  OverTimeView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import SwiftUI
import iTunesArchive

/// The most played artists or albums of the whole range, and the place of each in every year
/// (RFC 0008, Step 1).
struct OverTimeView: View {
  /// A change of the start, of the archive or of what is asked reads again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: String
    let limit: Int
    let scope: RankingScope
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("overTime.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("overTime.limit") private var limit = OverTimeContent.defaultLimit
  @SceneStorage("overTime.by") private var by = OverTimeContent.years
  @SceneStorage("overTime.year") private var year = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: RankingOverTimeModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: RankingOverTimeModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownSubject: RankingSubject {
    OverTimeContent.validSubject(subject)
  }

  private var shownLimit: Int {
    OverTimeContent.validLimit(limit)
  }

  /// A year of 0, or one with no plays, is the newest year that has plays.
  private var scope: RankingScope {
    OverTimeContent.validBy(by) == OverTimeContent.months ? .months(year: year) : .years
  }

  var body: some View {
    OverTimeContent(
      ranking: model.ranking, years: model.years, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      subject: $subject.showing { OverTimeContent.validSubject($0).rawValue },
      selectedLimit: $limit.showing { OverTimeContent.validLimit($0) },
      by: $by.showing { OverTimeContent.validBy($0) },
      selectedYear: $year.showing { [years = model.years] in
        years.contains($0) ? $0 : (years.last ?? 0)
      },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(
        policy: policy, counts: counts, subject: shownSubject.rawValue, limit: shownLimit,
        scope: scope)
    ) {
      await model.load(
        policy: policy, counts: counts, subject: shownSubject, limit: shownLimit, scope: scope)
    }
  }

  private var markdown: String {
    model.ranking.map {
      RankingMarkdown(
        title: OverTimeContent.title(
          of: $0, limit: shownLimit, timeZone: policy.timeZone, locale: locale),
        locale: locale
      ).format($0)
    } ?? ""
  }
}

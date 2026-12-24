//
//  ChangesView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI
import iTunesArchive

/// The artists or albums that are played clearly more, or clearly less, lately than before (RFC
/// 0008, Step 3).
struct ChangesView: View {
  /// A change of the start, of the archive or of what is asked works the changes out again. The
  /// limit only cuts the lists, so it does not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: String
    let days: Int
    let baseline: ChangeBaseline
    let endingYear: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("changes.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("changes.days") private var days = ChangesContent.defaultDays
  @SceneStorage("changes.limit") private var limit = ChangesContent.defaultLimit
  /// The year that the windows end with, or 0 for today.
  @SceneStorage("changes.ending") private var endingYear = 0
  /// What lately is compared with, as the raw value of a `ChangeBaseline`.
  @SceneStorage("changes.against") private var against = ChangeBaseline.daysBefore.rawValue

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: ChangesModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: ChangesModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownSubject: RankingSubject {
    ChangesContent.validSubject(subject)
  }

  private var shownDays: Int {
    ChangesContent.validDays(days)
  }

  private var shownLimit: Int {
    ChangesContent.validLimit(limit)
  }

  private var shownBaseline: ChangeBaseline {
    ChangesContent.validBaseline(against)
  }

  /// The years that can be chosen once the history is read, and any year that is over before then,
  /// so that a stored year is not read as today first.
  private var shownEndingYear: Int {
    ChangesContent.validEndingYear(
      endingYear,
      among: model.years.isEmpty
        ? nil : ChangesContent.endingYears(of: model.years, timeZone: policy.timeZone),
      timeZone: policy.timeZone)
  }

  var body: some View {
    ChangesContent(
      changes: model.changes, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      subject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      selectedDays: $days.showing { ChangesContent.validDays($0) },
      selectedLimit: $limit.showing { ChangesContent.validLimit($0) },
      against: $against.showing { ChangesContent.validBaseline($0).rawValue },
      endingYears: ChangesContent.endingYears(of: model.years, timeZone: policy.timeZone),
      endingYear: $endingYear.showing { [shownEndingYear] _ in shownEndingYear },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(
      id: LoadID(
        policy: policy, counts: counts, subject: shownSubject.rawValue, days: shownDays,
        baseline: shownBaseline, endingYear: shownEndingYear)
    ) {
      await model.load(
        policy: policy, counts: counts, subject: shownSubject, days: shownDays,
        against: shownBaseline,
        ending: ChangesContent.ending(ofYear: shownEndingYear, timeZone: policy.timeZone))
    }
  }

  private var markdown: String {
    model.changes.map {
      ChangesMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

//
//  FollowsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import SwiftUI
import iTunesArchive

/// What artist or album tends to come right after another (RFC 0008, Step 6).
struct FollowsView: View {
  /// A change of the start, of the archive or of the subject counts the pairs again. The limit
  /// only chooses what is shown, so it does not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: RankingSubject
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`. The subject is stored as its raw value.
  @SceneStorage("follows.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("follows.limit") private var limit = FollowsContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: FollowsModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: FollowsModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { FollowsContent.validLimit(limit) }
  private var shownSubject: RankingSubject { ChangesContent.validSubject(subject) }

  var body: some View {
    FollowsContent(
      follows: model.follows, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedSubject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      selectedLimit: $limit.showing { FollowsContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts, subject: shownSubject)) {
      await model.load(policy: policy, counts: counts, subject: shownSubject)
    }
  }

  private var markdown: String {
    model.follows.map {
      FollowsMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
private struct FollowsContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let follows: WhatFollows?
  let failure: String?
  /// How many pairs are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var selectedSubject: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $selectedSubject) {
          Text(ChangesWording.name(of: .artist, locale: locale)).tag(
            RankingSubject.artist.rawValue)
          Text(ChangesWording.name(of: .album, locale: locale)).tag(RankingSubject.album.rawValue)
        } label: {
          Text(
            "Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle,
            comment: "The label of the picker of how many pairs of artists or albums are shown.")
        }
        .fixedSize()
        if let copy, follows != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, follows != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let follows {
        if follows.window == nil {
          unavailable(SessionsWording.noDays(locale: locale))
        } else if !follows.split {
          unavailable(FollowsWording.noSessions(locale: locale))
        } else {
          report(of: follows)
        }
      }
    }
  }

  private func unavailable(_ description: String) -> some View {
    ContentUnavailableView {
      Label {
        Text(
          "Nothing Follows", bundle: #bundle,
          comment: "The title shown when no artist or album tends to come right after another.")
      } icon: {
        Image(systemName: "arrow.right.arrow.left")
      }
    } description: {
      Text(description)
    }
  }

  private func report(of follows: WhatFollows) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(FollowsWording.title(of: follows, timeZone: timeZone, locale: locale))
          .font(.headline)
        if let warning = FollowsWording.warning(for: follows, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        ForEach(FollowsWording.summaries(of: follows, locale: locale), id: \.self) { Text($0) }
        if follows.pairs.isEmpty {
          Text(FollowsWording.noPairs(locale: locale)).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(follows.pairs.prefix(limit).enumerated()), id: \.element.id) {
            index, pair in
            row(pair, place: index + 1)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(FollowsWording.notes(for: follows, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when the limit changes.
    .transaction { $0.animation = nil }
  }

  private func name(_ title: String, artist: String?) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
  }

  private func row(_ pair: FollowPair, place: Int) -> some View {
    let names = Group {
      name(pair.fromTitle, artist: pair.fromArtist)
      Image(systemName: "arrow.right").foregroundStyle(.secondary)
      name(pair.toTitle, artist: pair.toArtist)
    }
    let counts = VStack(alignment: .trailing, spacing: 0) {
      Text(FollowsWording.headline(of: pair, locale: locale))
      Text(FollowsWording.detail(of: pair, locale: locale))
        .font(.caption).foregroundStyle(.secondary)
    }
    .monospacedDigit()
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
          names
          counts
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit().foregroundStyle(
            .secondary
          )
          .frame(minWidth: 28, alignment: .trailing)
          names
          Spacer(minLength: 8)
          counts
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(FollowsWording.accessibilityLabel(of: pair, place: place, locale: locale))
    .accessibilityValue(FollowsWording.accessibilityValue(for: pair, locale: locale))
  }
}

private func sample(subject: RankingSubject = .artist, undatedShare: Double = 0.02) -> WhatFollows {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2022, month: 1, day: 2)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)) ?? .now
  let names: [(artist: String, album: String)] = [
    ("Stereolab", "Dots and Loops"), ("Broadcast", "Haha Sound"), ("Pram", "Dark Island"),
    ("Laetitia Sadier", "Find Me Finding You"), ("Cavern of Anti-Matter", "Void Beats"),
  ]
  func pair(_ from: Int, _ to: Int, count: Int, expected: Double) -> FollowPair {
    let album = subject == .album
    return FollowPair(
      from: from, to: to, fromTitle: album ? names[from].1 : names[from].0,
      fromArtist: album ? names[from].0 : nil, toTitle: album ? names[to].1 : names[to].0,
      toArtist: album ? names[to].0 : nil, count: count, expected: expected)
  }
  return WhatFollows(
    subject: subject, window: DateInterval(start: start, end: end), days: 1_815, split: true,
    steps: 40_000, same: 31_000, afterPause: 5_200,
    pairs: [
      pair(0, 1, count: 84, expected: 12.5), pair(1, 2, count: 40, expected: 6.1),
      pair(3, 0, count: 31, expected: 9.8), pair(4, 0, count: 12, expected: 2.2),
      pair(2, 4, count: 6, expected: 1.4),
    ], undatedShare: undatedShare)
}

#Preview("Artists") {
  FollowsContent(
    follows: sample(), failure: nil, limit: 20, timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.artist.rawValue), selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
  .frame(width: 720, height: 560)
}

#Preview("Albums") {
  FollowsContent(
    follows: sample(subject: .album, undatedShare: 0.3), failure: nil, limit: 20,
    timeZone: .gmt, selectedSubject: .constant(RankingSubject.album.rawValue),
    selectedLimit: .constant(20), copy: nil, export: nil
  )
  .padding()
}

#Preview("No pairs") {
  FollowsContent(
    follows: WhatFollows(
      subject: .album, window: DateInterval(start: .now, duration: 86_400 * 30), days: 30,
      split: true, steps: 900, same: 860, afterPause: 31), failure: nil, limit: 20,
    timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.album.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil)
}

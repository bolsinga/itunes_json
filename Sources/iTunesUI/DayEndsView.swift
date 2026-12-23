//
//  DayEndsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import SwiftUI
import iTunesArchive

/// The artists or albums that start and end a day (RFC 0008, Step 6).
struct DayEndsView: View {
  /// A change of the start, of the archive or of the subject finds the ends again. The kind and
  /// the limit only choose what is shown, so they do not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: RankingSubject
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`. The subject and the kind are stored as
  /// their raw values.
  @SceneStorage("dayEnds.subject") private var subject = RankingSubject.album.rawValue
  @SceneStorage("dayEnds.kind") private var kind = DayEnds.Kind.first.rawValue
  @SceneStorage("dayEnds.limit") private var limit = DayEndsContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: DayEndsModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: DayEndsModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { DayEndsContent.validLimit(limit) }
  private var shownKind: DayEnds.Kind { DayEndsContent.validKind(kind) }
  private var shownSubject: RankingSubject { ChangesContent.validSubject(subject) }

  var body: some View {
    DayEndsContent(
      ends: model.ends, failure: model.failure, kind: shownKind, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedSubject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      selectedKind: $kind.showing { DayEndsContent.validKind($0).rawValue },
      selectedLimit: $limit.showing { DayEndsContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts, subject: shownSubject)) {
      await model.load(policy: policy, counts: counts, subject: shownSubject)
    }
  }

  private var markdown: String {
    model.ends.map {
      DayEndsMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
private struct DayEndsContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let ends: DayEnds?
  let failure: String?
  let kind: DayEnds.Kind
  /// How many are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var selectedSubject: String
  @Binding var selectedKind: String
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// A stored kind that is not known is the first.
  static func validKind(_ stored: String) -> DayEnds.Kind {
    DayEnds.Kind(rawValue: stored) ?? .first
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
        Picker(selection: $selectedKind) {
          ForEach(DayEnds.Kind.allCases, id: \.self) {
            Text(DayEndsWording.name(of: $0)).tag($0.rawValue)
          }
        } label: {
          Text(
            "End of the Day", bundle: #bundle,
            comment: "The label of the picker of whether the start or the end of a day is shown.")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle,
            comment: "The label of the picker of how many artists or albums are shown.")
        }
        .fixedSize()
        if let copy, ends != nil {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, ends != nil {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let ends {
        if ends.window == nil {
          unavailable(SessionsWording.noDays(locale: locale))
        } else if !ends.split {
          unavailable(DayEndsWording.noSessions(locale: locale))
        } else {
          report(of: ends)
        }
      }
    }
  }

  private func unavailable(_ description: String) -> some View {
    ContentUnavailableView {
      Label {
        Text(
          "No First or Last", bundle: #bundle,
          comment: "The title shown when no artist or album starts or ends a day.")
      } icon: {
        Image(systemName: "sunrise")
      }
    } description: {
      Text(description)
    }
  }

  private func report(of ends: DayEnds) -> some View {
    let items = ends.items(by: kind, limit: limit)
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(DayEndsWording.title(of: ends, timeZone: timeZone, locale: locale))
          .font(.headline)
        if let warning = DayEndsWording.warning(for: ends, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        ForEach(DayEndsWording.summaries(of: ends, locale: locale), id: \.self) { Text($0) }
        Text(DayEndsWording.about(kind, subject: ends.subject, locale: locale))
          .font(.subheadline.bold())
        if items.isEmpty {
          Text(DayEndsWording.noItems(locale: locale)).foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            row(item, place: index + 1)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(DayEndsWording.notes(for: ends, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when the kind or the limit changes.
    .transaction { $0.animation = nil }
  }

  private func row(_ item: DayEndItem, place: Int) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(item.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = item.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let counts = VStack(alignment: .trailing, spacing: 0) {
      Text(DayEndsWording.headline(of: item, kind: kind, locale: locale))
      Text(DayEndsWording.detail(of: item, kind: kind, locale: locale))
        .font(.caption).foregroundStyle(.secondary)
    }
    .monospacedDigit()
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
          name
          counts
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit().foregroundStyle(
            .secondary
          )
          .frame(minWidth: 28, alignment: .trailing)
          name
          Spacer(minLength: 8)
          counts
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: item.title, artist: item.artist, locale: locale)
    )
    .accessibilityValue(DayEndsWording.accessibilityValue(for: item, kind: kind, locale: locale))
  }
}

private func sample(subject: RankingSubject = .album, undatedShare: Double = 0.02) -> DayEnds {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let start = calendar.date(from: DateComponents(year: 2022, month: 1, day: 2)) ?? .now
  let end = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22)) ?? .now
  let names: [(artist: String, album: String)] = [
    ("Stereolab", "Dots and Loops"), ("Broadcast", "Haha Sound"), ("Pram", "Dark Island"),
    ("Laetitia Sadier", "Find Me Finding You"), ("Cavern of Anti-Matter", "Void Beats"),
  ]
  func item(_ index: Int, played: Int, firsts: Int, lasts: Int, chance: Double) -> DayEndItem {
    let album = subject == .album
    return DayEndItem(
      id: index, title: album ? names[index].album : names[index].artist,
      artist: album ? names[index].artist : nil, daysPlayed: played, firsts: firsts,
      lasts: lasts, expectedFirsts: Double(played) * chance,
      expectedLasts: Double(played) * chance)
  }
  return DayEnds(
    subject: subject, window: DateInterval(start: start, end: end), days: 1_815, split: true,
    daysPlayed: 1_402, unsureFirsts: 6, pickedUp: 211, firstStart: 9 * 3_600 + 14 * 60,
    lastEnd: 23 * 3_600 + 52 * 60,
    items: [
      item(0, played: 120, firsts: 48, lasts: 12, chance: 0.2),
      item(1, played: 80, firsts: 20, lasts: 30, chance: 0.25),
      item(2, played: 40, firsts: 4, lasts: 22, chance: 0.2),
      item(3, played: 30, firsts: 9, lasts: 3, chance: 0.25),
      item(4, played: 25, firsts: 6, lasts: 9, chance: 0.2),
    ], undatedShare: undatedShare)
}

#Preview("First albums") {
  DayEndsContent(
    ends: sample(), failure: nil, kind: .first, limit: 20, timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.album.rawValue),
    selectedKind: .constant(DayEnds.Kind.first.rawValue), selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
  .frame(width: 720, height: 560)
}

#Preview("Last artists") {
  DayEndsContent(
    ends: sample(subject: .artist, undatedShare: 0.3), failure: nil, kind: .last, limit: 20,
    timeZone: .gmt, selectedSubject: .constant(RankingSubject.artist.rawValue),
    selectedKind: .constant(DayEnds.Kind.last.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil
  )
  .padding()
}

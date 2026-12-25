//
//  NextMonthView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import SwiftUI
import iTunesArchive

/// The chance that each artist or album is played in the month after the last whole month (RFC
/// 0008, "Next month").
struct NextMonthView: View {
  /// A change of the start, of the archive or of the subject finds the chances again. The limit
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
  @SceneStorage("nextMonth.subject") private var subject = RankingSubject.album.rawValue
  @SceneStorage("nextMonth.limit") private var limit = NextMonthContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: NextMonthModel
  private let counts: ArchiveCounts?

  init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: NextMonthModel(store: history))
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownLimit: Int { NextMonthContent.validLimit(limit) }
  private var shownSubject: RankingSubject { ChangesContent.validSubject(subject) }

  var body: some View {
    NextMonthContent(
      chances: model.chances, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      selectedSubject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      selectedLimit: $limit.showing { NextMonthContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } }
    )
    .task(id: LoadID(policy: policy, counts: counts, subject: shownSubject)) {
      await model.load(policy: policy, counts: counts, subject: shownSubject)
    }
  }

  private var markdown: String {
    model.chances.map {
      NextMonthMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the list, from values only.
private struct NextMonthContent: View {
  static let limits = [10, 20, 40]
  static let defaultLimit = 20

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let chances: MonthChances?
  let failure: String?
  /// How many are shown.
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
            comment: "The label of the picker of how many artists or albums are shown.")
        }
        .fixedSize()
        MarkdownButtons(
          copy: chances != nil ? copy : nil, export: chances != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let chances {
        if chances.wins, !chances.items.isEmpty {
          report(of: chances)
        } else {
          ContentUnavailableView {
            Label {
              Text(
                "No Chances", bundle: #bundle,
                comment: "The title shown when the chances of a play in a month cannot be shown.")
            } icon: {
              Image(systemName: "calendar.badge.clock")
            }
          } description: {
            Text(NextMonthWording.unavailable(for: chances, locale: locale))
          }
        }
      } else if failure == nil {
        // Finding the chances takes a moment.
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }

  private func report(of chances: MonthChances) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(NextMonthWording.title(of: chances, timeZone: timeZone, locale: locale))
          .font(.headline)
        if let score = NextMonthWording.score(of: chances, locale: locale) {
          Text(score)
        }
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(chances.items.prefix(limit).enumerated()), id: \.element.id) {
            index, item in
            row(item, place: index + 1)
          }
        }
        if let more = DayEndsWording.more(
          chances.items.count - min(chances.items.count, limit), subject: chances.subject,
          locale: locale)
        {
          Text(more).foregroundStyle(.secondary)
        }
        if let bands = chances.score?.bands, !bands.isEmpty {
          Text(NextMonthWording.bandsHeading(locale: locale)).font(.subheadline.bold())
          Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            ForEach(bands) { band in
              GridRow {
                Text(NextMonthWording.name(of: band, locale: locale))
                Text(NextMonthWording.result(of: band, locale: locale))
                  .foregroundStyle(.secondary)
              }
              .monospacedDigit()
              .accessibilityElement(children: .combine)
            }
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(NextMonthWording.notes(for: chances, locale: locale), id: \.self) { Text($0) }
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

  private func row(_ item: MonthChanceItem, place: Int) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(item.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = item.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let counts = VStack(alignment: .trailing, spacing: 0) {
      Text(NextMonthWording.chance(item.chance, locale: locale))
      Text(NextMonthWording.detail(of: item, timeZone: timeZone, locale: locale))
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
    .accessibilityValue(
      NextMonthWording.accessibilityValue(for: item, timeZone: timeZone, locale: locale))
  }
}

private func sampleMonth(_ month: Int) -> Date {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return calendar.date(from: DateComponents(year: 2026, month: month)) ?? .now
}

private func sample(subject: RankingSubject = .album, wins: Bool = true) -> MonthChances {
  let names: [(artist: String, album: String)] = [
    ("Stereolab", "Dots and Loops"), ("Broadcast", "Haha Sound"), ("Pram", "Dark Island"),
    ("Laetitia Sadier", "Find Me Finding You"), ("Cavern of Anti-Matter", "Void Beats"),
  ]
  let chances = [0.71, 0.58, 0.42, 0.27, 0.12]
  let played = [11, 9, 6, 4, 2]
  let items = names.indices.map { index in
    let album = subject == .album
    return MonthChanceItem(
      id: index, title: album ? names[index].album : names[index].artist,
      artist: album ? names[index].artist : nil, chance: chances[index],
      monthsPlayed: played[index], lastMonth: sampleMonth(11 - index))
  }
  let bands = [
    MonthChanceBand(lower: 0, upper: 0.1, cases: 30_000, meanChance: 0.05, played: 0.05),
    MonthChanceBand(lower: 0.1, upper: 0.25, cases: 4_000, meanChance: 0.15, played: 0.14),
    MonthChanceBand(lower: 0.25, upper: 0.5, cases: 2_000, meanChance: 0.35, played: 0.31),
    MonthChanceBand(lower: 0.5, upper: 1, cases: 500, meanChance: 0.6, played: 0.5),
  ]
  return MonthChances(
    subject: subject, month: sampleMonth(12), items: items,
    score: MonthChanceScore(
      months: 100, cases: 36_500, brier: wins ? 0.056 : 0.07, baseRateBrier: 0.066,
      lastMonthBrier: 0.065, yearShareBrier: 0.064, bands: bands))
}

#Preview("Albums") {
  NextMonthContent(
    chances: sample(), failure: nil, limit: 20, timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.album.rawValue), selectedLimit: .constant(20),
    copy: {}, export: {}
  )
  .padding()
  .frame(width: 720, height: 560)
}

#Preview("Finding") {
  NextMonthContent(
    chances: nil, failure: nil, limit: 20, timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.album.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil
  )
  .padding()
  .frame(width: 720, height: 400)
}

#Preview("No better than a guess") {
  NextMonthContent(
    chances: sample(subject: .artist, wins: false), failure: nil, limit: 20, timeZone: .gmt,
    selectedSubject: .constant(RankingSubject.artist.rawValue), selectedLimit: .constant(20),
    copy: nil, export: nil
  )
  .padding()
}

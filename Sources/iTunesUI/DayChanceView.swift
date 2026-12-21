//
//  DayChanceView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// How likely a day is to have a play of each of the artists or albums played on the most days
/// (RFC 0008, Step 4).
public struct DayChanceView: View {
  /// A change of the start, of the archive or of what is asked works the chances out again.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: String
    let days: Int
    let limit: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("dayChance.subject") private var subject = RankingSubject.artist.rawValue
  /// The last days, or 0 for all of the days whose plays have times.
  @SceneStorage("dayChance.days") private var days = DayChanceContent.defaultDays
  @SceneStorage("dayChance.limit") private var limit = DayChanceContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  @State private var model: DayChanceModel
  /// The row whose kinds of day are shown in a sheet.
  @State private var chosen: ItemDayChance?
  private let history: ListeningHistoryStore
  private let counts: ArchiveCounts?

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
    _model = State(initialValue: DayChanceModel(store: history))
    self.history = history
    self.counts = counts
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  public var body: some View {
    let subject = ChangesContent.validSubject(subject)
    let days = DayChanceContent.validDays(days)
    let limit = DayChanceContent.validLimit(limit)
    DayChanceContent(
      chances: model.chances, failure: model.failure, timeZone: policy.timeZone,
      subject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      selectedDays: $days.showing { DayChanceContent.validDays($0) },
      selectedLimit: $limit.showing { DayChanceContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } },
      choose: { chosen = $0 }
    )
    .sheet(item: $chosen) { item in
      DayLikelihoodView(
        history: history, policy: policy, counts: counts,
        subject: model.chances?.subject ?? subject, item: item, days: days > 0 ? days : nil
      )
      .environment(\.copyMarkdown, copyMarkdown)
      .environment(\.exportMarkdown, exportMarkdown)
      .environment(\.locale, locale)
    }
    .task(
      id: LoadID(
        policy: policy, counts: counts, subject: subject.rawValue, days: days, limit: limit)
    ) {
      await model.load(
        policy: policy, counts: counts, subject: subject, days: days > 0 ? days : nil,
        limit: limit)
    }
  }

  private var markdown: String {
    model.chances.map { DayChanceMarkdown(timeZone: policy.timeZone, locale: locale).format($0) }
      ?? ""
  }
}

/// The controls and the list, from values only.
struct DayChanceContent: View {
  /// The last days that can be chosen, and 0 for all of them.
  static let choices = [90, 180, 365, 0]
  static let defaultDays = 365
  static let limits = [10, 20, 40]
  static let defaultLimit = 10

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let chances: DayChances?
  let failure: String?
  let timeZone: TimeZone
  @Binding var subject: String
  @Binding var selectedDays: Int
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?
  /// Shows the kinds of day of a row. A row is not a button without it.
  var choose: ((ItemDayChance) -> Void)? = nil

  /// A stored number of days that is not offered is the default.
  static func validDays(_ stored: Int) -> Int {
    choices.contains(stored) ? stored : defaultDays
  }

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  var body: some View {
    VStack(spacing: 8) {
      ViewThatFits(in: .horizontal) {
        HStack {
          pickers
          buttons
        }
        VStack {
          HStack { pickers }
          HStack { buttons }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let chances {
        if chances.window == nil {
          unavailable(DayChanceWording.noDays(locale: locale))
        } else if chances.days < ListeningHistory.dayChanceMinimumDays {
          unavailable(DayChanceWording.tooFewDays(chances.days, locale: locale))
        } else if chances.items.isEmpty {
          NoPlaysView(systemImage: "dice")
        } else {
          report(of: chances)
        }
      } else if failure == nil {
        NoPlaysView(systemImage: "dice")
      }
    }
  }

  @ViewBuilder private var pickers: some View {
    Picker(selection: $subject) {
      Text(ChangesWording.name(of: .artist, locale: locale)).tag(RankingSubject.artist.rawValue)
      Text(ChangesWording.name(of: .album, locale: locale)).tag(RankingSubject.album.rawValue)
    } label: {
      Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
    }
    .fixedSize()
    Picker(selection: $selectedDays) {
      ForEach(Self.choices, id: \.self) { days in
        if days > 0 {
          Text(days.formatted(.days.locale(locale))).tag(days)
        } else {
          Text(
            "All Days With Times", bundle: #bundle,
            comment: "A choice to count all of the days whose plays have times."
          ).tag(days)
        }
      }
    } label: {
      Text(
        "Over", bundle: #bundle,
        comment: "The label of the picker of how many of the latest days are counted.")
    }
    .fixedSize()
    Picker(selection: $selectedLimit) {
      ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
    } label: {
      Text(
        "Top", bundle: #bundle,
        comment: "The label of the picker of how many of each list are shown.")
    }
    .fixedSize()
  }

  @ViewBuilder private var buttons: some View {
    MarkdownButtons(
      copy: chances?.window != nil ? copy : nil, export: chances?.window != nil ? export : nil)
  }

  private func unavailable(_ description: String) -> some View {
    ContentUnavailableView {
      Label {
        Text(
          "Not Enough Days", bundle: #bundle,
          comment: "The title shown when too few days have plays with times.")
      } icon: {
        Image(systemName: "calendar.badge.exclamationmark")
      }
    } description: {
      Text(description)
    }
  }

  private func report(of chances: DayChances) -> some View {
    // The bars share a scale, from none to a little past the highest end of a range.
    let top = min(1, (chances.items.map(\.range.upperBound).max() ?? 1) * 1.1)
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(DayChanceWording.title(of: chances, timeZone: timeZone, locale: locale))
          .font(.headline)
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(chances.items.enumerated()), id: \.element.id) { index, item in
            row(item, place: index + 1, in: chances, top: top)
          }
        }
        VStack(alignment: .leading, spacing: 2) {
          ForEach(DayChanceWording.notes(for: chances, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 4)
    }
    // Nothing animates when a picker changes.
    .transaction { $0.animation = nil }
  }

  private let barWidth: CGFloat = 160

  private func row(_ item: ItemDayChance, place: Int, in chances: DayChances, top: Double)
    -> some View
  {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(item.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = item.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let words = VStack(alignment: .trailing, spacing: 0) {
      Text(DayChanceWording.chance(of: item, locale: locale))
      Text(DayChanceWording.days(of: item, in: chances, locale: locale))
        .font(.caption).foregroundStyle(.secondary)
    }
    .monospacedDigit()
    let bar = DayChanceBar(chance: item.chance, range: item.range, top: top)
      .help(DayChanceWording.range(of: item, level: chances.level, locale: locale))
    let content = Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          words
          bar.frame(height: 14)
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(minWidth: 28, alignment: .trailing)
          name
          Spacer(minLength: 8)
          words
          bar.frame(width: barWidth, height: 14)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: item.title, artist: item.artist, locale: locale)
    )
    .accessibilityValue(DayChanceWording.accessibilityValue(for: item, in: chances, locale: locale))
    return Group {
      if let choose {
        Button {
          choose(item)
        } label: {
          content.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(
          Text(
            "Shows how much the weekday, the month and the days before change the chance.",
            bundle: #bundle, comment: "What choosing a row of the chances does."))
      } else {
        content
      }
    }
  }
}

/// A chance drawn from none at the left to `top` at the right: its range as a bar and the chance
/// as a dot. VoiceOver reads the words of the row, so the bar is hidden from it.
struct DayChanceBar: View {
  let chance: Double
  let range: ClosedRange<Double>
  let top: Double

  var body: some View {
    Canvas { context, size in
      func x(_ value: Double) -> CGFloat { size.width * min(max(value / max(top, 1e-9), 0), 1) }
      let middle = size.height / 2
      var track = Path()
      track.move(to: CGPoint(x: 0, y: middle))
      track.addLine(to: CGPoint(x: size.width, y: middle))
      context.stroke(track, with: .color(.secondary.opacity(0.3)), lineWidth: 1)
      let bar = CGRect(
        x: x(range.lowerBound), y: middle - 3,
        width: max(x(range.upperBound) - x(range.lowerBound), 2), height: 6)
      context.fill(
        Path(roundedRect: bar, cornerRadius: 3), with: .color(.accentColor.opacity(0.45)))
      let dot = CGRect(x: x(chance) - 4, y: middle - 4, width: 8, height: 8)
      context.fill(Path(ellipseIn: dot), with: .color(.accentColor))
    }
    .accessibilityHidden(true)
  }
}

private func sample(days: Int = 365, window: Bool = true) -> DayChances {
  let end = Date(timeIntervalSince1970: 1_797_638_400)
  func item(_ id: Int, _ title: String, _ played: Int, _ spread: Double, artist: String? = nil)
    -> ItemDayChance
  {
    let chance = Double(played) / Double(days)
    return ItemDayChance(
      id: id, title: title, artist: artist, days: played, chance: chance,
      range: max(0, chance - spread)...min(1, chance + spread), dispersion: 2)
  }
  return DayChances(
    subject: .artist,
    window: window
      ? DateInterval(start: end.addingTimeInterval(-Double(days) * 86_400), end: end) : nil,
    days: days, undatedShare: 0.02, level: 0.95,
    items: [
      item(1, "Stereolab", 212, 0.07), item(2, "The Beatles", 96, 0.05),
      item(3, "Broadcast", 41, 0.04), item(4, "Yo La Tengo", 12, 0.02),
    ])
}

#Preview("Chances") {
  DayChanceContent(
    chances: sample(), failure: nil, timeZone: .gmt, subject: .constant("artist"),
    selectedDays: .constant(365), selectedLimit: .constant(10), copy: {}, export: {}
  )
  .padding()
}

#Preview("Not enough days") {
  DayChanceContent(
    chances: sample(days: 12), failure: nil, timeZone: .gmt, subject: .constant("artist"),
    selectedDays: .constant(365), selectedLimit: .constant(10), copy: nil, export: nil)
}

#Preview("No days with times") {
  DayChanceContent(
    chances: sample(window: false), failure: nil, timeZone: .gmt, subject: .constant("artist"),
    selectedDays: .constant(365), selectedLimit: .constant(10), copy: nil, export: nil)
}

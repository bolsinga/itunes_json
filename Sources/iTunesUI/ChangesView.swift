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
public struct ChangesView: View {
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

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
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

  public var body: some View {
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

/// The controls and the lists, from values only.
struct ChangesContent: View {
  static let windows = [30, 90, 180]
  static let defaultDays = 90
  static let limits = [10, 20, 40]
  static let defaultLimit = 10

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let changes: RisingAndFalling?
  let failure: String?
  /// How many of each list are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var subject: String
  @Binding var selectedDays: Int
  @Binding var selectedLimit: Int
  /// What lately is compared with, as the raw value of a `ChangeBaseline`.
  @Binding var against: String
  /// The years that the windows can end with, newest first.
  let endingYears: [Int]
  /// The year that the windows end with, or 0 for today.
  @Binding var endingYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// Artists or albums. A stored subject that is not one of them is artists.
  static func validSubject(_ stored: String) -> RankingSubject {
    RankingSubject(rawValue: stored) == .album ? .album : .artist
  }

  /// A stored window that is not offered is the default.
  static func validDays(_ stored: Int) -> Int {
    windows.contains(stored) ? stored : defaultDays
  }

  /// A stored baseline that is not one is the days before.
  static func validBaseline(_ stored: String) -> ChangeBaseline {
    ChangeBaseline(rawValue: stored) ?? .daysBefore
  }

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  private static func calendar(in timeZone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
  }

  /// The years that are over and have a dated play, newest first. The current year is today.
  static func endingYears(of years: [Int], timeZone: TimeZone, now: Date = .now) -> [Int] {
    let current = calendar(in: timeZone).component(.year, from: now)
    return years.filter { $0 < current }.reversed()
  }

  /// A stored year that is not one of `years` is today (0). With no years yet, any year that is
  /// over is kept.
  static func validEndingYear(
    _ stored: Int, among years: [Int]?, timeZone: TimeZone, now: Date = .now
  ) -> Int {
    if let years { return years.contains(stored) ? stored : 0 }
    let current = calendar(in: timeZone).component(.year, from: now)
    return stored > 0 && stored < current ? stored : 0
  }

  /// The day after the windows that end with a year, January 1 of the next, or nil for today.
  static func ending(ofYear year: Int, timeZone: TimeZone) -> Date? {
    guard year > 0 else { return nil }
    return calendar(in: timeZone).date(from: DateComponents(year: year + 1, month: 1, day: 1))
  }

  /// The windows are cut by the start of the history, so the changes cannot be worked out.
  static func isTooShort(_ changes: RisingAndFalling) -> Bool { changes.isTruncated }

  /// No plays are in the windows, or not enough to say what is typical.
  static func hasNoPlays(_ changes: RisingAndFalling) -> Bool {
    changes.prior == nil || changes.beforePlays + changes.latelyPlays <= 0
  }

  var body: some View {
    VStack(spacing: 8) {
      // The controls are on one line when they fit, and the buttons go under the pickers when
      // they do not, so that no picker is cut short.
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
      if let changes {
        if Self.isTooShort(changes) {
          let days = ChangesWording.days(of: changes.before, timeZone: timeZone, locale: locale)
          ContentUnavailableView {
            Label {
              Text(
                "Not Enough History", bundle: #bundle,
                comment: "The title shown when the history does not reach back far enough.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(
              "The history shown starts after \(days). Choose fewer days, a later end, or an earlier start in the settings.",
              bundle: #bundle,
              comment: "Why the changes cannot be worked out. The variable is a range of days.")
          }
        } else if changes.isSparse {
          let days = ChangesWording.days(of: changes.before, timeZone: timeZone, locale: locale)
          ContentUnavailableView {
            Label {
              Text(
                "Snapshots Too Far Apart", bundle: #bundle,
                comment: "The title shown when the snapshots of a year earlier are too far apart.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(
              "The snapshots around \(days) are more than \(ListeningHistory.yearEarlierSnapshotGap) days apart, so too many of its plays have no time. Choose another end, or compare with the days before.",
              bundle: #bundle,
              comment:
                "Why a year earlier cannot be compared. The first variable is a range of days; the second is a number of days."
            )
          }
        } else if Self.hasNoPlays(changes) {
          noPlays
        } else {
          report(of: changes)
        }
      } else if failure == nil {
        noPlays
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
      ForEach(Self.windows, id: \.self) { Text($0.formatted(.days.locale(locale))).tag($0) }
    } label: {
      Text(
        "Lately", bundle: #bundle,
        comment: "The label of the picker of how many of the latest days are compared.")
    }
    .fixedSize()
    Picker(selection: $against) {
      Text(
        "The Days Before", bundle: #bundle,
        comment: "A choice to compare the latest days with the same number of days before them."
      ).tag(ChangeBaseline.daysBefore.rawValue)
      Text(
        "A Year Earlier", bundle: #bundle,
        comment: "A choice to compare the latest days with the same days a year earlier."
      ).tag(ChangeBaseline.yearEarlier.rawValue)
    } label: {
      Text(
        "Against", bundle: #bundle,
        comment: "The label of the picker of what the latest days are compared with.")
    }
    .fixedSize()
    Picker(selection: $endingYear) {
      Text("Today", bundle: #bundle, comment: "A choice that the latest days end today.").tag(0)
      ForEach(endingYears, id: \.self) {
        Text(
          "End of \(String($0))", bundle: #bundle,
          comment: "A choice that the latest days end at the end of a year. The variable is a year."
        ).tag($0)
      }
    } label: {
      Text(
        "Ending", bundle: #bundle,
        comment: "The label of the picker of when the latest days end.")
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
    if let copy, changes != nil {
      Button(action: copy) {
        Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
      }
    }
    if let export, changes != nil {
      Button(action: export) {
        Text("Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
      }
    }
  }

  private var noPlays: some View {
    ContentUnavailableView {
      Label {
        Text("No Plays", bundle: #bundle, comment: "The title shown when a report has no plays.")
      } icon: {
        Image(systemName: "arrow.up.arrow.down")
      }
    } description: {
      Text(
        "There are no plays in these days in the history that is shown.", bundle: #bundle,
        comment: "Why the changes are empty.")
    }
  }

  private func report(of changes: RisingAndFalling) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(ChangesWording.title(of: changes, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = ChangesWording.warning(for: changes, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        section(of: changes, rising: true)
        section(of: changes, rising: false)
        VStack(alignment: .leading, spacing: 2) {
          ForEach(ChangesWording.notes(for: changes, locale: locale), id: \.self) { Text($0) }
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

  private func section(of changes: RisingAndFalling, rising: Bool) -> some View {
    let list = rising ? changes.rising : changes.falling
    let color: Color = rising ? .blue : .orange
    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(ChangesWording.heading(rising: rising, locale: locale)).font(.title3.bold())
        Spacer()
        if !list.isEmpty && !dynamicTypeSize.isAccessibilitySize {
          ChangeScaleHeader().frame(width: barWidth)
        }
      }
      if list.isEmpty {
        Text(ChangesWording.nothing(rising: rising, locale: locale)).foregroundStyle(.secondary)
      } else {
        ForEach(Array(list.prefix(limit).enumerated()), id: \.element.id) { index, change in
          row(change, place: index + 1, color: color, level: changes.level)
        }
        if let more = ChangesWording.more(
          list.count - min(list.count, limit), rising: rising, locale: locale)
        {
          Text(more).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }

  private let barWidth: CGFloat = 220

  private func row(_ change: ItemChange, place: Int, color: Color, level: Double) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(change.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = change.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let plays = Text(ChangesWording.beforeAndLately(change, locale: locale)).monospacedDigit()
      .foregroundStyle(.secondary)
    let bar = ChangeRangeBar(ratio: change.ratio, range: change.range, color: color)
      .help(ChangesWording.words(for: change, level: level, locale: locale))
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          plays
          bar
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit().foregroundStyle(
            .secondary
          )
          .frame(minWidth: 28, alignment: .trailing)
          name
          Spacer(minLength: 8)
          plays
          bar.frame(width: barWidth)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: change.title, artist: change.artist, locale: locale)
    )
    .accessibilityValue(
      ChangesWording.accessibilityValue(for: change, level: level, locale: locale))
  }
}

private func sample(estimatedShare: Double = 0.02, isTruncated: Bool = false) -> RisingAndFalling {
  let day = 86_400.0
  let end = Date(timeIntervalSince1970: 1_797_638_400)
  func change(
    _ id: Int, _ title: String, _ before: Double, _ lately: Double, _ range: ClosedRange<Double>
  )
    -> ItemChange
  {
    ItemChange(
      id: id, title: title, artist: nil, before: before, lately: lately,
      ratio: (range.lowerBound * range.upperBound).squareRoot(), range: range)
  }
  return RisingAndFalling(
    subject: .artist,
    before: DateInterval(start: end.addingTimeInterval(-180 * day), duration: 90 * day),
    lately: DateInterval(start: end.addingTimeInterval(-90 * day), duration: 90 * day),
    isTruncated: isTruncated, dispersion: 6.5, beforePlays: 1_200, latelyPlays: 1_500,
    estimatedShare: estimatedShare, prior: GammaPrior(shape: 0.6, rate: 0.4), level: 0.99,
    rising: [
      change(1, "Stereolab", 12, 61, 1.9...9.5), change(2, "The Beatles", 40, 95, 1.4...3.5),
      change(3, "Broadcast", 0.3, 22, 3.1...40),
    ],
    falling: [change(4, "Led Zeppelin", 80, 20, 0.15...0.5)],
    unsureRising: 14, unsureFalling: 9)
}

#Preview("Changes") {
  ChangesContent(
    changes: sample(), failure: nil, limit: 10, timeZone: .gmt, subject: .constant("artist"),
    selectedDays: .constant(90), selectedLimit: .constant(10), against: .constant("daysBefore"),
    endingYears: [2025, 2024],
    endingYear: .constant(0), copy: {}, export: {}
  )
  .padding()
}

#Preview("Many estimated") {
  ChangesContent(
    changes: sample(estimatedShare: 0.4), failure: nil, limit: 2, timeZone: .gmt,
    subject: .constant("artist"), selectedDays: .constant(90), selectedLimit: .constant(10),
    against: .constant("daysBefore"), endingYears: [2025, 2024], endingYear: .constant(0), copy: {},
    export: {}
  )
  .padding()
}

#Preview("Not enough history") {
  ChangesContent(
    changes: sample(isTruncated: true), failure: nil, limit: 10, timeZone: .gmt,
    subject: .constant("artist"), selectedDays: .constant(90), selectedLimit: .constant(10),
    against: .constant("daysBefore"), endingYears: [2025, 2024], endingYear: .constant(0),
    copy: nil, export: nil)
}

#Preview("Failed") {
  ChangesContent(
    changes: nil, failure: "The archive was left in the middle of an update.", limit: 10,
    timeZone: .gmt, subject: .constant("artist"), selectedDays: .constant(90),
    selectedLimit: .constant(10), against: .constant("daysBefore"), endingYears: [2025, 2024],
    endingYear: .constant(0), copy: nil,
    export: nil)
}

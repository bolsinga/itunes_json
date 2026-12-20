//
//  LongRunView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI
import iTunesArchive

/// The artists or albums that you drifted away from, or toward, over the years (RFC 0008, Step 3).
public struct LongRunView: View {
  /// A change of the start, of the archive or of what is asked works the trends out again. The
  /// limit only cuts the lists, so it does not.
  private struct LoadID: Hashable {
    let policy: ListeningPolicy
    let counts: ArchiveCounts?
    let subject: String
    let period: LongRunPeriod
    let waitMonths: Int
    let atLeast: Int
  }

  /// The start of the history is for the whole app, and is chosen in its settings.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// These are per window, so they are `@SceneStorage`.
  @SceneStorage("longRun.subject") private var subject = RankingSubject.artist.rawValue
  @SceneStorage("longRun.period") private var period = LongRunPeriod.year.rawValue
  @SceneStorage("longRun.wait") private var waitMonths = LongRunContent.defaultWait
  @SceneStorage("longRun.atLeast") private var atLeast = LongRunContent.defaultAtLeast
  @SceneStorage("longRun.limit") private var limit = LongRunContent.defaultLimit

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  /// The colors of the lists and their charts, unless others are given.
  public static let defaultAwayColor = Color.orange
  public static let defaultTowardColor = Color.blue

  @State private var model: LongRunModel
  private let counts: ArchiveCounts?
  private let awayColor: Color
  private let towardColor: Color

  /// - Parameter awayColor: The color of what you drifted away from.
  /// - Parameter towardColor: The color of what you drifted toward.
  public init(
    history: ListeningHistoryStore, counts: ArchiveCounts? = nil,
    awayColor: Color = LongRunView.defaultAwayColor,
    towardColor: Color = LongRunView.defaultTowardColor
  ) {
    _model = State(initialValue: LongRunModel(store: history))
    self.counts = counts
    self.awayColor = awayColor
    self.towardColor = towardColor
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shownSubject: RankingSubject { ChangesContent.validSubject(subject) }
  private var shownPeriod: LongRunPeriod { LongRunContent.validPeriod(period) }
  private var shownWait: Int { LongRunContent.validWait(waitMonths) }
  /// The periods of the history shown, when it is of the period asked for.
  private var knownPeriods: Int? {
    model.longRun.flatMap { $0.period == shownPeriod ? $0.periods.count : nil }
  }
  private var shownAtLeast: Int { LongRunContent.validAtLeast(atLeast, periods: knownPeriods) }
  private var shownLimit: Int { LongRunContent.validLimit(limit) }

  public var body: some View {
    LongRunContent(
      longRun: model.longRun, failure: model.failure, limit: shownLimit,
      timeZone: policy.timeZone,
      subject: $subject.showing { ChangesContent.validSubject($0).rawValue },
      period: $period.showing { LongRunContent.validPeriod($0).rawValue },
      waitMonths: $waitMonths.showing { LongRunContent.validWait($0) },
      atLeast: $atLeast.showing { [knownPeriods] in
        LongRunContent.validAtLeast($0, periods: knownPeriods)
      },
      selectedLimit: $limit.showing { LongRunContent.validLimit($0) },
      copy: copyMarkdown.map { action in { action.perform(markdown) } },
      export: exportMarkdown.map { action in { action.perform(markdown) } },
      awayColor: awayColor, towardColor: towardColor
    )
    .task(
      id: LoadID(
        policy: policy, counts: counts, subject: shownSubject.rawValue, period: shownPeriod,
        waitMonths: shownWait, atLeast: shownAtLeast)
    ) {
      await model.load(
        policy: policy, counts: counts, subject: shownSubject, period: shownPeriod,
        waitMonths: shownWait, atLeast: shownAtLeast)
    }
  }

  private var markdown: String {
    model.longRun.map {
      LongRunMarkdown(limit: shownLimit, timeZone: policy.timeZone, locale: locale).format($0)
    } ?? ""
  }
}

/// The controls and the lists, from values only.
struct LongRunContent: View {
  static let waits = [0, 6, 12, 24]
  static let defaultWait = 12
  static let atLeasts = [7, 8, 10, 12]
  static let defaultAtLeast = 7
  static let limits = [10, 20, 40]
  static let defaultLimit = 10

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale

  let longRun: LongRun?
  let failure: String?
  /// How many of each list are shown.
  let limit: Int
  let timeZone: TimeZone
  @Binding var subject: String
  /// The raw value of a `LongRunPeriod`.
  @Binding var period: String
  @Binding var waitMonths: Int
  @Binding var atLeast: Int
  @Binding var selectedLimit: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var awayColor = LongRunView.defaultAwayColor
  var towardColor = LongRunView.defaultTowardColor

  /// A stored period that is not one is a year.
  static func validPeriod(_ stored: String) -> LongRunPeriod {
    LongRunPeriod(rawValue: stored) ?? .year
  }

  /// A stored wait that is not offered is the default.
  static func validWait(_ stored: Int) -> Int {
    waits.contains(stored) ? stored : defaultWait
  }

  /// A stored number of periods that is not offered is the default. Once the periods of the history
  /// are known, one that is more than it has is the most that fits, or the fewest offered.
  static func validAtLeast(_ stored: Int, periods: Int? = nil) -> Int {
    let offered = atLeasts.contains(stored) ? stored : defaultAtLeast
    guard let periods, offered > periods else { return offered }
    return atLeasts.last { $0 <= periods } ?? atLeasts[0]
  }

  /// The numbers of periods that fit in the history, or all of them before it is known.
  static func atLeasts(fitting periods: Int?) -> [Int] {
    guard let periods else { return atLeasts }
    let fitting = atLeasts.filter { $0 <= periods }
    return fitting.isEmpty ? [atLeasts[0]] : fitting
  }

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// "None", "6 Months", "1 Year" or "2 Years".
  static func name(ofWait months: Int, locale: Locale = .current) -> String {
    switch months {
    case 0:
      String(
        localized: LocalizedStringResource(
          "None", locale: locale, bundle: #bundle,
          comment: "A choice not to wait after the first song of an artist or album is added."))
    case let months where months.isMultiple(of: 12):
      String(
        localized: LocalizedStringResource(
          "\(months / 12) Years", locale: locale, bundle: #bundle,
          comment:
            "A choice of how long to wait after the first song of an artist or album is added. The variable is a number of years."
        ))
    default:
      String(
        localized: LocalizedStringResource(
          "\(months) Months", locale: locale, bundle: #bundle,
          comment:
            "A choice of how long to wait after the first song of an artist or album is added. The variable is a number of months."
        ))
    }
  }

  /// Why the trends cannot be worked out: the history has fewer complete periods than a trend
  /// needs.
  static func tooShort(_ longRun: LongRun, locale: Locale = .current) -> String {
    let needed = LongRunWording.periods(longRun.atLeast, of: longRun.period, locale: locale)
    let had = LongRunWording.periods(longRun.periods.count, of: longRun.period, locale: locale)
    return String(
      localized: LocalizedStringResource(
        "A trend needs \(needed), and the history shown has \(had) in full. Choose fewer, half-years, or an earlier start in the settings.",
        locale: locale, bundle: #bundle,
        comment:
          "Why the drift cannot be worked out. The variables are numbers of periods, such as 7 years and 5 years."
      ))
  }

  /// No item has a play in its periods.
  static func hasNoPlays(_ longRun: LongRun) -> Bool {
    longRun.growing.isEmpty && longRun.fading.isEmpty && longRun.unsureGrowing == 0
      && longRun.unsureFading == 0 && longRun.tooFewPeriods == 0 && longRun.tooSparse == 0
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
      if let longRun {
        if longRun.isTooShort {
          ContentUnavailableView {
            Label {
              Text(
                "Not Enough History", bundle: #bundle,
                comment: "The title shown when the history does not reach back far enough.")
            } icon: {
              Image(systemName: "calendar.badge.exclamationmark")
            }
          } description: {
            Text(Self.tooShort(longRun, locale: locale))
          }
        } else if Self.hasNoPlays(longRun) {
          noPlays
        } else {
          report(of: longRun)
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
    Picker(selection: $period) {
      Text("Year", bundle: #bundle, comment: "A choice to follow the drift year by year.")
        .tag(LongRunPeriod.year.rawValue)
      Text(
        "6 Months", bundle: #bundle, comment: "A choice to follow the drift half-year by half-year."
      )
      .tag(LongRunPeriod.halfYear.rawValue)
    } label: {
      Text(
        "Every", bundle: #bundle,
        comment: "The label of the picker of how long each period of the drift is.")
    }
    .fixedSize()
    Picker(selection: $waitMonths) {
      ForEach(Self.waits, id: \.self) { Text(Self.name(ofWait: $0, locale: locale)).tag($0) }
    } label: {
      Text(
        "Wait After Adding", bundle: #bundle,
        comment:
          "The label of the picker of how long to wait after the first song of an artist or album is added before following it."
      )
    }
    .fixedSize()
    Picker(selection: $atLeast) {
      ForEach(Self.atLeasts(fitting: longRun.map(\.periods.count)), id: \.self) {
        Text($0.formatted(.number.locale(locale))).tag($0)
      }
    } label: {
      Text(
        "At Least", bundle: #bundle,
        comment:
          "The label of the picker of how many periods an artist or album needs to be judged."
      )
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
    if let copy, longRun != nil {
      Button(action: copy) {
        Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
      }
    }
    if let export, longRun != nil {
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
        Image(systemName: "chart.line.uptrend.xyaxis")
      }
    } description: {
      Text(
        "There are no plays in the history that is shown.", bundle: #bundle,
        comment: "Why the drift is empty.")
    }
  }

  private func report(of longRun: LongRun) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(LongRunWording.title(of: longRun, timeZone: timeZone, locale: locale)).font(.headline)
        if let warning = LongRunWording.warning(for: longRun, locale: locale) {
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
        section(of: longRun, growing: false)
        section(of: longRun, growing: true)
        VStack(alignment: .leading, spacing: 2) {
          ForEach(LongRunWording.notes(for: longRun, locale: locale), id: \.self) { Text($0) }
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

  private func section(of longRun: LongRun, growing: Bool) -> some View {
    let list = growing ? longRun.growing : longRun.fading
    let color = growing ? towardColor : awayColor
    return VStack(alignment: .leading, spacing: 6) {
      Text(LongRunWording.heading(growing: growing, locale: locale)).font(.title3.bold())
      if list.isEmpty {
        Text(LongRunWording.nothing(growing: growing, subject: longRun.subject, locale: locale))
          .foregroundStyle(.secondary)
      } else {
        ForEach(Array(list.prefix(limit).enumerated()), id: \.element.id) { index, trend in
          row(trend, place: index + 1, color: color, level: longRun.level)
        }
        if let more = LongRunWording.more(
          list.count - min(list.count, limit), growing: growing, locale: locale)
        {
          Text(more).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }

  private let chartSize = CGSize(width: 140, height: 30)

  private func row(_ trend: ItemTrend, place: Int, color: Color, level: Double) -> some View {
    let name = VStack(alignment: .leading, spacing: 0) {
      Text(trend.title).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      if let artist = trend.artist {
        Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    let drift = Text(LongRunWording.drift(for: trend, timeZone: timeZone, locale: locale))
    let plays = Text(LongRunWording.playsAndSpan(of: trend, timeZone: timeZone, locale: locale))
      .monospacedDigit()
      .font(.caption).foregroundStyle(.secondary)
    let chart = ShareSparkline(shares: trend.shares, fitted: trend.fitted, color: color)
      .frame(width: chartSize.width, height: chartSize.height)
    return Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline) {
            Text(RowWording.place(place, locale: locale)).foregroundStyle(.secondary)
            name
          }
          drift
          plays
          chart
        }
      } else {
        HStack(alignment: .center) {
          Text(RowWording.place(place, locale: locale)).monospacedDigit().foregroundStyle(
            .secondary
          )
          .frame(minWidth: 28, alignment: .trailing)
          name
          Spacer(minLength: 8)
          VStack(alignment: .trailing, spacing: 0) {
            drift
            plays
          }
          chart
        }
      }
    }
    .help(LongRunWording.words(for: trend, level: level, locale: locale))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      RowWording.accessibilityLabel(
        place: place, title: trend.title, artist: trend.artist, locale: locale)
    )
    .accessibilityValue(
      LongRunWording.accessibilityValue(
        for: trend, level: level, timeZone: timeZone, locale: locale))
  }
}

private func sample(period: LongRunPeriod = .year, estimatedShare: Double = 0.02) -> LongRun {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  let periods = (0..<(period == .year ? 11 : 22)).compactMap { index -> DateInterval? in
    let start = calendar.date(
      from: DateComponents(year: 2015, month: 1 + index * period.months, day: 1))
    let end = calendar.date(
      from: DateComponents(year: 2015, month: 1 + (index + 1) * period.months, day: 1))
    guard let start, let end else { return nil }
    return DateInterval(start: start, end: end)
  }
  func trend(_ id: Int, _ title: String, _ from: Int, _ plays: Double, _ range: ClosedRange<Double>)
    -> ItemTrend
  {
    let perYear = (range.lowerBound * range.upperBound).squareRoot()
    let perPeriod = pow(perYear, Double(period.months) / 12)
    // A drift with some wobble around it, the same each time the preview is drawn.
    let fitted = periods.indices.map { index -> Double? in
      index < from ? nil : 0.02 * pow(perPeriod, Double(index - from))
    }
    let shares = fitted.enumerated().map { index, value in
      value.map { $0 * (1 + 0.3 * sin(Double(index) * 1.7 + Double(id))) }
    }
    return ItemTrend(
      id: id, title: title, artist: nil, first: periods[from], last: periods[periods.count - 1],
      periods: periods.count - from, plays: plays, perYear: perYear, range: range, shares: shares,
      fitted: fitted)
  }
  return LongRun(
    subject: .artist, period: period, alignment: .month(1), periods: periods, waitMonths: 12,
    atLeast: 7, level: 0.99,
    estimatedShare: estimatedShare,
    growing: [
      trend(1, "Stereolab", 2, 1_840, 1.18...1.62), trend(2, "Broadcast", 4, 610, 1.05...2.4),
    ],
    fading: [trend(3, "Led Zeppelin", 0, 2_312, 0.62...0.88)], unsureGrowing: 41,
    unsureFading: 57, tooFewPeriods: 112)
}

#Preview("Drift") {
  LongRunContent(
    longRun: sample(), failure: nil, limit: 10, timeZone: .gmt, subject: .constant("artist"),
    period: .constant("year"), waitMonths: .constant(12),
    atLeast: .constant(7),
    selectedLimit: .constant(10), copy: {}, export: {}
  )
  .padding()
}

#Preview("By half-year, many estimated") {
  LongRunContent(
    longRun: sample(period: .halfYear, estimatedShare: 0.3), failure: nil, limit: 10,
    timeZone: .gmt, subject: .constant("artist"), period: .constant("halfYear"),
    waitMonths: .constant(0), atLeast: .constant(10), selectedLimit: .constant(10), copy: {},
    export: {}
  )
  .padding()
}

#Preview("Not enough history") {
  LongRunContent(
    longRun: LongRun(
      subject: .artist, period: .year, periods: [], waitMonths: 12, atLeast: 7, level: 0.99,
      estimatedShare: 0, growing: [], fading: [], unsureGrowing: 0, unsureFading: 0,
      tooFewPeriods: 0), failure: nil, limit: 10, timeZone: .gmt, subject: .constant("artist"),
    period: .constant("year"), waitMonths: .constant(12),
    atLeast: .constant(7),
    selectedLimit: .constant(10), copy: nil, export: nil)
}

#Preview("Other colors") {
  LongRunContent(
    longRun: sample(), failure: nil, limit: 10, timeZone: .gmt, subject: .constant("artist"),
    period: .constant("year"), waitMonths: .constant(12), atLeast: .constant(7),
    selectedLimit: .constant(10), copy: nil, export: nil, awayColor: .purple, towardColor: .green
  )
  .padding()
}

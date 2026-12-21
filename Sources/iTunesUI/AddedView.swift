//
//  AddedView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// What the Added report shows. More come with later steps.
enum AddedShow: String, CaseIterable {
  case years
  case calendar
  case onThisDate

  var name: LocalizedStringResource {
    switch self {
    case .years:
      LocalizedStringResource(
        "Years", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added each year.")
    case .calendar:
      LocalizedStringResource(
        "Calendar", bundle: #bundle,
        comment: "A choice of the report of the songs added: the songs added on each day of a year."
      )
    case .onThisDate:
      LocalizedStringResource(
        "On This Date", bundle: #bundle,
        comment:
          "A choice of the report of the songs added: the songs added on a date in each year."
      )
    }
  }
}

/// The songs added to the library over time (RFC 0008, Step 7). It is of the whole history,
/// whatever the start of the plays in the settings is.
public struct AddedView: View {
  /// A change of the archive, of the time zone, of what is shown, of the year of the calendar or of
  /// the date reads again.
  private struct LoadID: Hashable {
    let timeZone: TimeZone
    let counts: ArchiveCounts?
    let show: AddedShow
    let year: Int
    let month: Int
    let day: Int
  }

  /// The start of the plays is for the whole app. Only its time zone is used here.
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  /// This is per window, so it is `@SceneStorage`, and it is stored as its raw value.
  @SceneStorage("added.show") private var show = AddedShow.years.rawValue
  /// The year of the calendar, per window. 0 is the newest year that songs were added in.
  @SceneStorage("added.calendar.year") private var calendarYear = 0
  /// The date, per window. 0 is today, which is the date until one is chosen.
  @SceneStorage("added.onThisDate.month") private var month = 0
  @SceneStorage("added.onThisDate.day") private var day = 0

  @Environment(\.copyMarkdown) private var copyMarkdown
  @Environment(\.exportMarkdown) private var exportMarkdown
  @Environment(\.locale) private var locale

  /// The color of the songs added, unless another is given. It is not the color of the plays, so
  /// the report is not taken for one of them.
  public static let defaultColor = Color.green

  @State private var model: AddedModel
  @State private var calendarModel: AddedCalendarModel
  @State private var dateModel: AddedOnThisDateModel
  private let counts: ArchiveCounts?
  private let color: Color

  /// - Parameter color: The color of the songs added.
  public init(
    history: ListeningHistoryStore, counts: ArchiveCounts? = nil,
    color: Color = AddedView.defaultColor
  ) {
    _model = State(initialValue: AddedModel(store: history))
    _calendarModel = State(initialValue: AddedCalendarModel(store: history))
    _dateModel = State(initialValue: AddedOnThisDateModel(store: history))
    self.counts = counts
    self.color = color
  }

  private var policy: ListeningPolicy {
    ListeningSettings.policy(sinceYear: sinceYear)
  }

  private var shown: AddedShow { AddedShow(rawValue: show) ?? .years }

  /// The date that is shown: what is stored if it is a date, and today's month or day if not.
  private var date: OnThisDate {
    OnThisDate(month: month, day: day, in: policy.timeZone)
  }

  public var body: some View {
    let show = $show.showing { AddedShow.validRaw($0, fallback: .years) }
    let copy = copyMarkdown.map { action in { action.perform(markdown) } }
    let export = exportMarkdown.map { action in { action.perform(markdown) } }
    Group {
      switch shown {
      case .years:
        AddedContent(
          years: model.years, soFar: model.soFar, measure: model.measure, failure: model.failure,
          show: show, copy: copy, export: export, color: color)
      case .calendar:
        AddedCalendarContent(
          calendar: calendarModel.calendar, years: calendarModel.years,
          failure: calendarModel.failure, timeZone: policy.timeZone, show: show,
          selectedYear: $calendarYear.showing { [years = calendarModel.years] in
            years.contains($0) ? $0 : (years.last ?? 0)
          },
          copy: copy, export: export, color: color)
      case .onThisDate:
        AddedOnThisDateContent(
          date: date, years: dateModel.years, anyAdded: dateModel.anyAdded,
          failure: dateModel.failure, show: show,
          month: $month.showing { OnThisDate(month: $0, day: day, in: policy.timeZone).month },
          day: $day.showing { OnThisDate(month: month, day: $0, in: policy.timeZone).day },
          copy: copy, export: export)
      }
    }
    .task(
      id: LoadID(
        timeZone: policy.timeZone, counts: counts, show: shown, year: calendarYear,
        month: date.month, day: date.day)
    ) {
      switch shown {
      case .years: await model.load(policy: policy, counts: counts)
      case .calendar:
        await calendarModel.load(policy: policy, counts: counts, year: calendarYear)
      case .onThisDate:
        await dateModel.load(policy: policy, counts: counts, month: date.month, day: date.day)
      }
    }
  }

  private var markdown: String {
    switch shown {
    case .years:
      AddedMarkdown(locale: locale).format(
        AddedMarkdown.Input(years: model.years, soFar: model.soFar))
    case .calendar:
      calendarModel.calendar.map {
        AddedCalendarMarkdown(timeZone: policy.timeZone, locale: locale).format($0)
      } ?? ""
    case .onThisDate:
      AddedOnThisDateMarkdown(date: date, locale: locale).format(dateModel.years)
    }
  }
}

/// The controls and the chart, from values only.
struct AddedContent: View {
  let years: [YearAdditions]
  let soFar: AdditionsSoFar?
  /// The measure of the history shown, which the words come from, and nil until one is shown.
  let measure: ListeningMeasure?
  let failure: String?
  /// The raw value of an `AddedShow`.
  @Binding var show: String
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var color = AddedView.defaultColor

  @Environment(\.locale) private var locale

  private var words: ListeningWording {
    ListeningWording(measure: measure ?? .additions, locale: locale)
  }

  /// At most about 8 labels on the axis, so the years of a long history do not run into each other.
  static func labelledYears(_ years: [YearAdditions]) -> [String] {
    let step = max(1, (years.count + 7) / 8)
    return years.enumerated().filter { $0.offset % step == 0 }.map { String($0.element.year) }
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        AddedShowPicker(show: $show)
        if let copy, !years.isEmpty {
          Button(action: copy) {
            Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
          }
        }
        if let export, !years.isEmpty {
          Button(action: export) {
            Text(
              "Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
          }
        }
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if years.isEmpty {
        if failure == nil {
          NoSongsAddedView()
        }
      } else {
        report
      }
    }
  }

  /// The name of the axis of the years.
  private var yearLabel: String {
    String(
      localized: LocalizedStringResource(
        "Year", locale: locale, bundle: #bundle,
        comment: "The name of the axis of the years of a chart."))
  }

  /// How wide a bar is, as a share of the width of its year. The dots and the break mark are drawn
  /// over the bar, so they need the width.
  private static let barWidth = 0.8

  private var scale: AddedScale? { AddedScale(years) }

  /// The years whose bars are cut, oldest first.
  private var cutYears: [YearAdditions] {
    guard let scale else { return [] }
    return years.filter { scale.cut.contains($0.year) }
  }

  /// A bar for each year: the songs not added in bulk, with the songs added in bulk on top of them
  /// in a light fill that the dots are drawn over. A cut bar stops near the top and has its number.
  private var chart: some View {
    let scale = scale
    let yearLabel = yearLabel
    let unit = words.unit
    return Chart(years) { year in
      let key = String(year.year)
      let height = scale?.height(of: year) ?? Double(year.songs)
      let regular = Double(year.songs - year.bulkSongs)
      BarMark(
        x: .value(yearLabel, key), yStart: .value(unit, 0), yEnd: .value(unit, regular),
        width: .ratio(Self.barWidth)
      )
      .cornerRadius(0)
      .foregroundStyle(color)
      .accessibilityLabel(key)
      .accessibilityValue(AddedWording.summary(of: year, locale: locale))
      if year.bulkSongs > 0 {
        BarMark(
          x: .value(yearLabel, key), yStart: .value(unit, regular), yEnd: .value(unit, height),
          width: .ratio(Self.barWidth)
        )
        .cornerRadius(0)
        .foregroundStyle(DottedFill.base(color))
        .accessibilityLabel(key)
        .accessibilityValue(AddedWording.bulk(of: year, locale: locale) ?? "")
        .annotation(position: .top) {
          if scale?.cut.contains(year.year) == true {
            Text(year.songs.formatted(.number.locale(locale))).font(.caption).monospacedDigit()
              .accessibilityHidden(true)
          }
        }
      }
    }
    .chartXAxis { AxisMarks(values: Self.labelledYears(years)) }
    .chartYScale(domain: 0...(scale?.axisTop ?? Double(years.map(\.songs).max() ?? 0)))
    .chartYAxisLabel(unit)
    .chartOverlay { proxy in marks(over: proxy, scale: scale) }
    .barHover { [locale] in AddedWording.tooltip(for: $0, in: years, locale: locale) }
    .frame(minHeight: 160, maxHeight: 280)
  }

  /// The dots over the songs added in bulk, and the break mark across each cut bar. They are drawn
  /// over the chart, as the stripes of an estimate are, so they are sharp at any size.
  private func marks(over proxy: ChartProxy, scale: AddedScale?) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        let parts: [(dots: CGRect, cut: Bool)] = years.compactMap { year in
          guard year.bulkSongs > 0,
            let band = proxy.positionRange(forX: String(year.year)),
            let top = proxy.position(forY: scale?.height(of: year) ?? Double(year.songs)),
            let bottom = proxy.position(forY: Double(year.songs - year.bulkSongs))
          else { return nil }
          let width = (band.upperBound - band.lowerBound) * Self.barWidth
          let rect = CGRect(
            x: frame.minX + (band.lowerBound + band.upperBound) / 2 - width / 2,
            y: frame.minY + min(top, bottom), width: width, height: abs(bottom - top))
          return (rect, scale?.cut.contains(year.year) == true)
        }
        Canvas { context, _ in
          for part in parts {
            DottedFill.draw(dots: part.dots, color: color, in: context)
            if part.cut { Self.drawBreak(across: part.dots, in: context) }
          }
        }
      }
    }
    .allowsHitTesting(false)
  }

  /// Two zigzag lines across the top of a cut bar, with the background between them, so the bar
  /// reads as broken.
  static func drawBreak(across bar: CGRect, in context: GraphicsContext) {
    let middle = bar.minY + min(12, bar.height / 3)
    let gap: CGFloat = 4
    let step: CGFloat = 4
    func zigzag(at y: CGFloat) -> Path {
      var path = Path()
      var x = bar.minX - step
      var up = true
      path.move(to: CGPoint(x: x, y: y))
      while x < bar.maxX + step {
        x += step
        path.addLine(to: CGPoint(x: x, y: y + (up ? -2 : 2)))
        up.toggle()
      }
      return path
    }
    var inside = context
    inside.clip(to: Path(bar.insetBy(dx: -1, dy: -1)))
    var band = zigzag(at: middle - gap / 2)
    band.addPath(zigzag(at: middle + gap / 2))
    inside.stroke(zigzag(at: middle), with: .style(.background), lineWidth: gap)
    inside.stroke(band, with: .color(.secondary), lineWidth: 1)
  }

  private var report: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(words.eachYear).font(.headline)
      if let soFar {
        Text(AddedWording.soFar(soFar, locale: locale)).font(.callout)
      }
      chart
      if years.contains(where: { $0.bulkSongs > 0 }) {
        HStack(spacing: 8) {
          DottedSwatch(color: color).frame(width: 14, height: 14).accessibilityHidden(true)
          Text(AddedWording.bulkLegend(locale: locale))
        }
        .font(.caption)
      }
      List(years.reversed()) { year in
        HStack(alignment: .firstTextBaseline) {
          Text(String(year.year)).monospacedDigit()
          Spacer()
          VStack(alignment: .trailing) {
            Text(words.count(year.songs))
            Text(AddedWording.details(of: year, locale: locale))
              .font(.caption).foregroundStyle(.secondary)
            if let bulk = AddedWording.bulk(of: year, locale: locale) {
              Text(bulk).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        if let note = AddedWording.cutNote(cutYears, first: years.first?.year, locale: locale) {
          Text(note)
        }
        ForEach(AddedWording.notes(locale: locale), id: \.self) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

/// The picker of what the Added report shows, which is hidden while there is only one thing.
struct AddedShowPicker: View {
  /// The raw value of an `AddedShow`.
  @Binding var show: String

  var body: some View {
    if AddedShow.allCases.count > 1 {
      Picker(selection: $show) {
        ForEach(AddedShow.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
      } label: {
        Text("Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
      }
      .fixedSize()
    }
  }
}

/// What the Added report shows when the archive has no songs with a date added.
struct NoSongsAddedView: View {
  var body: some View {
    ContentUnavailableView {
      Label {
        Text(
          "No Songs Added", bundle: #bundle,
          comment: "The title shown when the archive has no songs added.")
      } icon: {
        Image(systemName: "music.note.list")
      }
    } description: {
      Text(
        "The archive has no songs with a date added.", bundle: #bundle,
        comment: "Why the report of the songs added is empty.")
    }
  }
}

private let sampleYears = [
  YearAdditions(
    year: 2003, songs: 4_129, albums: 352, newArtists: 210, duration: 1_000_000_000,
    bulkSongs: 4_129, bulkDays: 2),
  YearAdditions(
    year: 2004, songs: 2_731, albums: 230, newArtists: 120, duration: 640_000_000,
    bulkSongs: 2_034, bulkDays: 12),
  YearAdditions(year: 2005, songs: 0, albums: 0, newArtists: 0, duration: 0),
  YearAdditions(year: 2006, songs: 812, albums: 70, newArtists: 31, duration: 190_000_000),
  YearAdditions(year: 2007, songs: 1_204, albums: 96, newArtists: 31, duration: 274_000_000),
]

#Preview("Added each year") {
  AddedContent(
    years: sampleYears, soFar: AdditionsSoFar(year: 2007, songs: 140, lastYearSongs: 210),
    measure: .additions, failure: nil, show: .constant("years"), copy: {}, export: {}
  )
  .padding()
}

#Preview("Nothing added") {
  AddedContent(
    years: [], soFar: nil, measure: .additions, failure: nil, show: .constant("years"),
    copy: nil, export: nil)
}

#Preview("Another color") {
  AddedContent(
    years: sampleYears, soFar: nil, measure: .additions, failure: nil, show: .constant("years"),
    copy: nil, export: nil, color: .teal
  )
  .padding()
}

#Preview("Bulk not cut") {
  AddedContent(
    years: [
      YearAdditions(
        year: 2010, songs: 900, albums: 70, newArtists: 20, duration: 200_000_000, bulkSongs: 300,
        bulkDays: 1),
      YearAdditions(year: 2011, songs: 700, albums: 60, newArtists: 15, duration: 150_000_000),
    ], soFar: nil, measure: .additions, failure: nil, show: .constant("years"), copy: nil,
    export: nil
  )
  .padding()
}

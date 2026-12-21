//
//  OverTimeView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import Charts
import SwiftUI
import iTunesArchive

/// The most played artists or albums of the whole range, and the place of each in every year
/// (RFC 0008, Step 1).
public struct OverTimeView: View {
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

  public init(history: ListeningHistoryStore, counts: ArchiveCounts? = nil) {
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

  public var body: some View {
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

/// The controls and the chart, from values only.
struct OverTimeContent: View {
  static let limits = [5, 10, 20]
  static let defaultLimit = 5

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale
  /// The dot that the pointer is on.
  @State private var hovered: Hovered?

  let ranking: RankingOverTime?
  /// The years that have plays, for the year of the months.
  let years: [Int]
  let failure: String?
  /// How many items are drawn.
  let limit: Int
  let timeZone: TimeZone
  @Binding var subject: String
  @Binding var selectedLimit: Int
  /// `years` or `months`.
  @Binding var by: String
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  /// The share of a year's plays with no time from which its places are said to be uncertain.
  static let uncertainShare = 0.05

  /// Artists or albums. A stored subject that is not one of them is artists.
  static func validSubject(_ stored: String) -> RankingSubject {
    RankingSubject(rawValue: stored) == .album ? .album : .artist
  }

  static let years = "years"
  static let months = "months"

  /// The years of the range or the months of a year. A stored one that is not one of them is the
  /// years.
  static func validBy(_ stored: String) -> String { stored == months ? months : years }

  /// A stored limit that is not offered is the default.
  static func validLimit(_ stored: Int) -> Int {
    limits.contains(stored) ? stored : defaultLimit
  }

  /// The lowest place that is drawn. An item that ranked lower is drawn there and says its place,
  /// so the lines of the most played are not squeezed by one far down.
  static func lowestPlace(for limit: Int) -> Int {
    max(limit * 2, 10)
  }

  /// The lowest place of an item, when it is below the chart. The legend says it, since the chart
  /// only has an arrow there.
  static func lowestPlaceBelowChart(of item: RankedOverTime, limit: Int) -> Int? {
    item.ranks.compactMap(\.rank).max().flatMap { $0 > lowestPlace(for: limit) ? $0 : nil }
  }

  /// The places that have a number on the axis.
  static func axisPlaces(for limit: Int) -> [Int] {
    let lowest = lowestPlace(for: limit)
    return lowest <= 20 ? Array(1...lowest) : [1] + Array(stride(from: 5, through: lowest, by: 5))
  }

  static func name(of period: RankingPeriod, locale: Locale = .current) -> String {
    period.name(locale: locale)
  }

  /// The short name of a month for the axis.
  static func shortMonthName(_ month: Int, timeZone: TimeZone, locale: Locale = .current) -> String
  {
    ReportWording.shortMonthName(month, locale: locale)
  }

  /// The years of a ranking, as "2020 – 2025".
  private static func span(of ranking: RankingOverTime, locale: Locale) -> String {
    let years = ranking.periods.map(\.year)
    guard let first = years.min(), let last = years.max() else { return "" }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    guard let start = calendar.date(from: DateComponents(year: first, month: 1, day: 1)),
      let end = calendar.date(from: DateComponents(year: last + 1, month: 1, day: 1))
    else { return "" }
    return DateInterval(start: start, end: end).formatted(
      PeriodSpanFormatStyle(timeZone: .gmt, locale: locale))
  }

  static func title(
    of ranking: RankingOverTime, limit: Int, timeZone: TimeZone = .current,
    locale: Locale = .current
  ) -> String {
    switch (ranking.subject == .album, ranking.scope) {
    case (false, .years):
      let span = span(of: ranking, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "The \(limit) most played artists, \(span), and where each stood in each year",
          locale: locale, bundle: #bundle,
          comment:
            "The title of the places of the most played artists in each year. The first variable is how many; the second is a range of years."
        ))
    case (true, .years):
      let span = span(of: ranking, locale: locale)
      return String(
        localized: LocalizedStringResource(
          "The \(limit) most played albums, \(span), and where each stood in each year",
          locale: locale, bundle: #bundle,
          comment:
            "The title of the places of the most played albums in each year. The first variable is how many; the second is a range of years."
        ))
    case (false, .months(let year)):
      let year = String(year)
      return String(
        localized: LocalizedStringResource(
          "The \(limit) most played artists of \(year), and where each stood in each month",
          locale: locale, bundle: #bundle,
          comment:
            "The title of the places of the most played artists of a year in each month. The first variable is how many; the second is a year."
        ))
    case (true, .months(let year)):
      let year = String(year)
      return String(
        localized: LocalizedStringResource(
          "The \(limit) most played albums of \(year), and where each stood in each month",
          locale: locale, bundle: #bundle,
          comment:
            "The title of the places of the most played albums of a year in each month. The first variable is how many; the second is a year."
        ))
    }
  }

  /// What the chart does not say by itself: what the places are of, and which periods are not
  /// reliable or not over.
  static func notes(of ranking: RankingOverTime, locale: Locale = .current) -> [String] {
    let months = ranking.scope != .years
    var notes = [
      months
        ? String(
          localized: LocalizedStringResource(
            "Places are among all of the month and count the plays that have a time. The chart follows the most played of the year.",
            locale: locale, bundle: #bundle,
            comment: "A note under the chart of the places in each month."))
        : String(
          localized: LocalizedStringResource(
            "Places are among all of the year and count the plays that have a time. The chart follows the most played of the whole range.",
            locale: locale, bundle: #bundle,
            comment: "A note under the chart of the places in each year."
          ))
    ]
    let uncertain = ranking.periods.filter { $0.undatedShare >= uncertainShare }.map {
      name(of: $0, locale: locale)
    }
    if !uncertain.isEmpty {
      let share = uncertainShare.formatted(.percent.precision(.fractionLength(0)).locale(locale))
      let periods = uncertain.formatted(.list(type: .and).locale(locale))
      notes.append(
        months
          ? String(
            localized: LocalizedStringResource(
              "In \(periods), \(share) or more of the plays have no time and are not ranked, so a place can be off.",
              locale: locale, bundle: #bundle,
              comment:
                "A note under the chart of the places in each month. The first variable is a list of months; the second is a percentage."
            ))
          : String(
            localized: LocalizedStringResource(
              "In \(periods), \(share) or more of the plays have no time and are not ranked, so a place can be one or two off.",
              locale: locale, bundle: #bundle,
              comment:
                "A note under the chart of the places in each year. The first variable is a list of years; the second is a percentage."
            )))
      notes.append(ReportWording.timeOfLastPlay(locale: locale))
    }
    if let partial = ranking.partialPeriod {
      notes.append(ReportWording.notOver(name(of: partial, locale: locale), locale: locale))
    }
    return notes
  }

  /// A shape for each item, which with its color tells the lines apart. The same shapes are in the
  /// legend under the chart, so a line is found by its color and its shape.
  private static var symbols: [(shape: BasicChartSymbolShape, image: String)] {
    [
      (.circle, "circle.fill"), (.square, "square.fill"), (.triangle, "triangle.fill"),
      (.diamond, "diamond.fill"), (.pentagon, "pentagon.fill"), (.plus, "plus"),
      (.cross, "xmark"), (.asterisk, "asterisk"),
    ]
  }

  /// The eight colors that can be told apart, in the order that they are used, for a light and a
  /// dark background. More lines than that cannot have a color each, so a line also has a shape
  /// and a way its line is drawn.
  private static let palette: (light: [Int], dark: [Int]) = (
    [0x2A78D6, 0xEB6834, 0x1BAF7A, 0xEDA100, 0xE87BA4, 0x008300, 0x6250D6, 0xE34948],
    [0x3987E5, 0xD95926, 0x199E70, 0xC98500, 0xD55181, 0x008300, 0x9085E9, 0xE66767]
  )

  /// What makes a line like no other of up to 24. The first eight have each their own color and
  /// shape, and are solid. The next eight use the colors again with a dashed line, and the shape
  /// that is one along, so that no two lines have the same color and shape. The last eight are
  /// dotted. It depends only on the place in the order of the plays, so a line has the same look
  /// whatever the limit is.
  struct LineLook: Equatable {
    let colorSlot: Int
    let shapeSlot: Int
    /// 0 is solid, 1 dashed, 2 dotted.
    let tier: Int

    var dash: [CGFloat] { [[], [6, 3], [1, 3]][tier] }
  }

  static func look(at index: Int) -> LineLook {
    let count = palette.light.count
    return LineLook(
      colorSlot: index % count, shapeSlot: (index + index / count) % symbols.count,
      tier: min(index / count, 2))
  }

  /// What tells the lines apart in the chart. Two albums can have one name, so it is not the name.
  private static func key(of item: RankedOverTime) -> String { String(item.id) }

  private func color(at index: Int) -> Color {
    let slot = Self.look(at: index).colorSlot
    let hex = (colorScheme == .dark ? Self.palette.dark : Self.palette.light)[slot]
    return Color(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }

  private func symbol(at index: Int) -> (shape: BasicChartSymbolShape, image: String) {
    Self.symbols[Self.look(at: index).shapeSlot]
  }

  /// The line and the shape of an item, as the chart draws them.
  private func swatch(at index: Int) -> some View {
    let look = Self.look(at: index)
    return HStack(spacing: 2) {
      Path { path in
        path.move(to: CGPoint(x: 0, y: 4))
        path.addLine(to: CGPoint(x: 18, y: 4))
      }
      .stroke(color(at: index), style: StrokeStyle(lineWidth: 2, dash: look.dash))
      .frame(width: 18, height: 8)
      Image(systemName: symbol(at: index).image).foregroundStyle(color(at: index))
    }
    .accessibilityHidden(true)
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Picker(selection: $subject) {
          ForEach([RankingSubject.artist, .album], id: \.self) {
            Text(ReportWording.subjects($0, locale: locale)).tag($0.rawValue)
          }
        } label: {
          Text(
            "Show", bundle: #bundle, comment: "The label of the picker of what the report shows.")
        }
        Picker(selection: $by) {
          Text("Year", bundle: #bundle, comment: "A choice to show the places in each year.")
            .tag(Self.years)
          Text(
            "Month", bundle: #bundle,
            comment: "A choice to show the places in each month of a year."
          )
          .tag(Self.months)
        } label: {
          Text(
            "By", bundle: #bundle,
            comment: "The label of the picker of whether the places are of years or months.")
        }
        if by == Self.months {
          Picker(selection: $selectedYear) {
            ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
          } label: {
            Text("Year", bundle: #bundle, comment: "The label of the picker of the year shown.")
          }
        }
        Picker(selection: $selectedLimit) {
          ForEach(Self.limits, id: \.self) { Text($0.formatted(.number.locale(locale))).tag($0) }
        } label: {
          Text(
            "Top", bundle: #bundle, comment: "The label of the picker of how many are shown.")
        }
        MarkdownButtons(
          copy: ranking != nil ? copy : nil, export: ranking != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let ranking, !ranking.items.isEmpty {
        chart(of: ranking)
        legend(of: ranking)
        VStack(alignment: .leading, spacing: 2) {
          Text(Self.title(of: ranking, limit: limit, timeZone: timeZone, locale: locale))
            .font(.caption.bold())
          ForEach(Self.notes(of: ranking, locale: locale), id: \.self) { Text($0) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      } else if failure == nil {
        NoPlaysView(systemImage: "chart.line.uptrend.xyaxis")
      }
    }
  }

  /// The names of the lines, with the color and the shape of each, in the order of their plays.
  private func legend(of ranking: RankingOverTime) -> some View {
    LazyVGrid(
      columns: [GridItem(.adaptive(minimum: 200), alignment: .leading)], alignment: .leading
    ) {
      ForEach(Array(ranking.items.enumerated()), id: \.element.id) { index, item in
        HStack(spacing: 4) {
          swatch(at: index)
          Text(item.title).lineLimit(1)
          Text(item.totalPlays.formatted(.number.locale(locale))).foregroundStyle(.secondary)
          if let lowest = Self.lowestPlaceBelowChart(of: item, limit: limit) {
            Text(
              "↓ \(lowest)", bundle: #bundle,
              comment:
                "The lowest place of an artist or album, which is below the chart. The variable is the place."
            ).foregroundStyle(.secondary)
          }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
      }
    }
  }

  /// A place's period for VoiceOver: the year, or the month and its year.
  private func label(of place: PeriodRank) -> String {
    guard let month = place.month else { return String(place.year) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let date = calendar.date(from: DateComponents(year: place.year, month: month)) ?? .now
    return date.formatted(
      Date.FormatStyle(locale: locale, timeZone: .gmt).month(.abbreviated).year())
  }

  /// What VoiceOver reads for a place that is below the chart.
  static func belowChart(_ place: Int, in period: String, plays: Int, locale: Locale) -> String {
    let count = plays.formatted(.plays.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "Place \(place) in \(period), below the chart, \(count)", locale: locale, bundle: #bundle,
        comment:
          "The place of an artist or album that is below the chart. The first variable is the place; the second is a year or a month; the third is a number of plays, such as 120 plays."
      ))
  }

  /// A dot of a line, and where it is in the chart.
  private struct Hovered: Equatable {
    let item: Int
    let place: Int
    let at: CGPoint
  }

  /// How close the pointer has to be to a dot to be on it.
  static let hoverRadius: CGFloat = 14

  /// The index of the nearest of some points that is within `radius` of a location, or nil. The
  /// nearer of two that are as far is the first.
  static func nearest(to location: CGPoint, among points: [CGPoint], within radius: CGFloat)
    -> Int?
  {
    var best: (index: Int, distance: CGFloat)?
    for (index, point) in points.enumerated() {
      let distance = hypot(point.x - location.x, point.y - location.y)
      if distance <= radius, distance < (best?.distance ?? .infinity) {
        best = (index, distance)
      }
    }
    return best?.index
  }

  /// The dot that the pointer is on. A dot below the chart is where its arrow is.
  private func dot(
    at location: CGPoint, in ranking: RankingOverTime, proxy: ChartProxy, frame: CGRect
  )
    -> Hovered?
  {
    let lowest = Self.lowestPlace(for: limit)
    var found = [(item: Int, place: Int)]()
    var points = [CGPoint]()
    for (itemIndex, item) in ranking.items.enumerated() {
      for (placeIndex, place) in item.ranks.enumerated() {
        guard let rank = place.rank,
          let position = proxy.position(
            for: (x: Double(place.position), y: -Double(min(rank, lowest))))
        else { continue }
        found.append((itemIndex, placeIndex))
        points.append(CGPoint(x: frame.minX + position.x, y: frame.minY + position.y))
      }
    }
    guard let index = Self.nearest(to: location, among: points, within: Self.hoverRadius) else {
      return nil
    }
    return Hovered(item: found[index].item, place: found[index].place, at: points[index])
  }

  /// What a dot is: the name of its item, and its place and plays in its period.
  private func tooltip(for hovered: Hovered, in ranking: RankingOverTime) -> ChartTooltipContent {
    let item = ranking.items[hovered.item]
    let place = item.ranks[hovered.place]
    return ChartTooltipContent(
      title: MarkdownWords.name(item.title, artist: item.artist, locale: locale),
      lines: [
        ReportWording.place(
          place.rank ?? 0, in: label(of: place), plays: place.plays, locale: locale)
      ])
  }

  /// The pointer picks a dot, which gets a ring and says what it is.
  private func hoverOverlay(of ranking: RankingOverTime, proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        ZStack(alignment: .topLeading) {
          Color.clear.contentShape(Rectangle())
            .onContinuousHover { phase in
              switch phase {
              case .active(let location):
                let found = dot(at: location, in: ranking, proxy: proxy, frame: frame)
                if found != hovered { hovered = found }
              case .ended:
                if hovered != nil { hovered = nil }
              }
            }
          if let hovered, hovered.item < ranking.items.count,
            hovered.place < ranking.items[hovered.item].ranks.count
          {
            Circle().stroke(color(at: hovered.item), lineWidth: 2)
              .frame(width: 16, height: 16).position(hovered.at).allowsHitTesting(false)
            PlacedTooltip(
              content: tooltip(for: hovered, in: ranking), anchor: hovered.at,
              container: geometry.size)
          }
        }
      }
    }
  }

  private func chart(of ranking: RankingOverTime) -> some View {
    let lowest = Self.lowestPlace(for: limit)
    let keys = ranking.items.map { Self.key(of: $0) }
    let colors = ranking.items.indices.map { color(at: $0) }
    let shapes = ranking.items.indices.map { symbol(at: $0).shape }
    let isMonths = ranking.scope != .years
    let first = isMonths ? 1 : Double(ranking.periods.first?.position ?? 0)
    let last = isMonths ? 12 : Double(ranking.periods.last?.position ?? 0)
    return Chart {
      ForEach(Array(ranking.items.enumerated()), id: \.element.id) { index, item in
        ForEach(item.ranks) { place in
          if let rank = place.rank {
            // Rank 1 is at the top, so the places are plotted as negative numbers.
            let height = -Double(min(rank, lowest))
            LineMark(
              x: .value(ChartLabels.period, Double(place.position)),
              y: .value(ChartLabels.place, height),
              series: .value(ChartLabels.name, Self.key(of: item))
            )
            .foregroundStyle(by: .value(ChartLabels.name, Self.key(of: item)))
            .lineStyle(StrokeStyle(lineWidth: 2, dash: Self.look(at: index).dash))
            if rank > lowest {
              // A place below the chart is an arrow at the bottom, with no text that can run into
              // the others. The place is in the legend, in the table and read out.
              PointMark(
                x: .value(ChartLabels.period, Double(place.position)),
                y: .value(ChartLabels.place, height)
              )
              .symbol {
                Image(systemName: "arrow.down").font(.caption.bold()).foregroundStyle(
                  color(at: index))
              }
              .accessibilityLabel(item.title)
              .accessibilityValue(
                Self.belowChart(rank, in: label(of: place), plays: place.plays, locale: locale))
            } else {
              PointMark(
                x: .value(ChartLabels.period, Double(place.position)),
                y: .value(ChartLabels.place, height)
              )
              .foregroundStyle(by: .value(ChartLabels.name, Self.key(of: item)))
              .symbol(by: .value(ChartLabels.name, Self.key(of: item)))
              .accessibilityLabel(item.title)
              .accessibilityValue(
                ReportWording.place(rank, in: label(of: place), plays: place.plays, locale: locale)
              )
            }
          }
        }
      }
    }
    .chartForegroundStyleScale(domain: keys, range: colors)
    .chartSymbolScale(domain: keys, range: shapes)
    .chartLegend(.hidden)
    .chartXScale(domain: (first - 0.5)...(last + 0.5))
    .chartYScale(domain: -(Double(lowest) + 0.5)...(-0.5))
    .chartXAxis {
      AxisMarks(values: ranking.periods.map { Double($0.position) }) { value in
        AxisGridLine()
        AxisValueLabel {
          if let position = value.as(Double.self) {
            Text(
              isMonths
                ? Self.shortMonthName(Int(position), timeZone: timeZone, locale: locale)
                : String(Int(position)))
          }
        }
      }
    }
    .chartYAxis {
      AxisMarks(position: .leading, values: Self.axisPlaces(for: limit).map { -Double($0) }) {
        value in
        AxisGridLine()
        AxisValueLabel {
          if let place = value.as(Double.self) {
            Text(Int(-place).formatted(.number.locale(locale)))
          }
        }
      }
    }
    .chartYAxisLabel { Text(ChartLabels.place) }
    .chartOverlay { proxy in hoverOverlay(of: ranking, proxy: proxy) }
    // The scales do not change with the data, and nothing animates when a picker changes.
    .transaction { $0.animation = nil }
    .frame(minHeight: 260)
  }
}

private func sample(limit: Int = 3) -> RankingOverTime {
  func item(_ id: Int, _ name: String, _ ranks: [Int?]) -> RankedOverTime {
    RankedOverTime(
      id: id, title: name, artist: nil, totalPlays: 100,
      ranks: ranks.enumerated().map {
        PeriodRank(year: 2020 + $0.offset, rank: $0.element, plays: $0.element.map { 50 - $0 } ?? 0)
      })
  }
  return RankingOverTime(
    subject: .artist,
    periods: (2020...2025).map { RankingPeriod(year: $0, undatedShare: $0 == 2020 ? 0.14 : 0.01) },
    items: [
      item(1, "Stereolab", [1, 2, 1, 3, 2, 1]), item(2, "The Beatles", [2, 1, 4, nil, 1, 2]),
      item(3, "Led Zeppelin", [3, 5, 2, 1, 87, 4]),
    ], partialPeriod: RankingPeriod(year: 2025, undatedShare: 0.01))
}

private func sampleMonths() -> RankingOverTime {
  func item(_ id: Int, _ name: String, _ ranks: [Int?]) -> RankedOverTime {
    RankedOverTime(
      id: id, title: name, artist: nil, totalPlays: 100,
      ranks: ranks.enumerated().map {
        PeriodRank(
          year: 2025, month: $0.offset + 1, rank: $0.element, plays: $0.element.map { 50 - $0 } ?? 0
        )
      })
  }
  return RankingOverTime(
    subject: .artist, scope: .months(year: 2025),
    periods: (1...12).map {
      RankingPeriod(year: 2025, month: $0, undatedShare: $0 < 3 ? 0.08 : 0.01)
    },
    items: [
      item(1, "Stereolab", [1, 2, 1, 3, 2, 1, 1, 4, 2, 1, 3, 1]),
      item(2, "The Beatles", [2, 1, 4, nil, 1, 2, 3, 1, 12, 2, 1, 2]),
      item(3, "Led Zeppelin", [3, 5, 2, 1, 87, 4, nil, 2, 3, 4, 2, 3]),
    ], partialPeriod: RankingPeriod(year: 2025, month: 12, undatedShare: 0.01))
}

#Preview("Three items") {
  OverTimeContent(
    ranking: sample(), years: [2020, 2025], failure: nil, limit: 5, timeZone: .gmt,
    subject: .constant("artist"), selectedLimit: .constant(5), by: .constant("years"),
    selectedYear: .constant(2025), copy: {}, export: {})
}

#Preview("Months") {
  OverTimeContent(
    ranking: sampleMonths(), years: [2020, 2025], failure: nil, limit: 5, timeZone: .gmt,
    subject: .constant("artist"), selectedLimit: .constant(5), by: .constant("months"),
    selectedYear: .constant(2025), copy: {}, export: {})
}

#Preview("No plays") {
  OverTimeContent(
    ranking: nil, years: [], failure: nil, limit: 5, timeZone: .gmt, subject: .constant("artist"),
    selectedLimit: .constant(5), by: .constant("years"), selectedYear: .constant(0), copy: nil,
    export: nil)
}

#Preview("Failed") {
  OverTimeContent(
    ranking: nil, years: [], failure: "The archive was left in the middle of an update.", limit: 5,
    timeZone: .gmt, subject: .constant("artist"), selectedLimit: .constant(5),
    by: .constant("years"), selectedYear: .constant(0), copy: nil, export: nil)
}

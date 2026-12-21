//
//  DayChanceGrid.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import SwiftUI
import iTunesArchive

/// The share of the days with a play of an artist or album by weekday and month (RFC 0008, Step
/// 4): a row for each weekday in the order of the locale's week and a column for each month, with
/// the weekday over all of the months at the right and the month over all of the weekdays at the
/// bottom, as text so that they are not read as cells.
struct DayChanceGrid: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.locale) private var locale

  let likelihood: DayLikelihood
  let firstWeekday: Int

  /// The cell or total that the pointer is on.
  @State private var hovered: GridSpot?

  /// How dark a share is, 0 for none to 1 for the highest share of the grid. The square root
  /// keeps the many small shares from all being the palest step.
  static func shade(_ share: Double, highest: Double) -> Double {
    guard share > 0, highest > 0 else { return 0 }
    return min((share / highest).squareRoot(), 1)
  }

  var body: some View {
    let highest = likelihood.grid.map(\.share).max() ?? 0
    let weekdays = DayLikelihoodSection.weekdays(firstWeekday: firstWeekday)
    Grid(horizontalSpacing: 2, verticalSpacing: 2) {
      GridRow {
        Color.clear.frame(width: 0, height: 0)
        ForEach(1...12, id: \.self) { month in
          Text(ReportWording.shortMonthName(month, locale: locale))
            .font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        Text(DayLikelihoodWording.allMonths(locale: locale))
          .font(.caption2).foregroundStyle(.secondary)
      }
      ForEach(weekdays, id: \.self) { weekday in
        GridRow {
          Text(DayLikelihoodWording.shortWeekdayName(weekday, locale: locale))
            .font(.caption).foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
          ForEach(1...12, id: \.self) { month in
            cell(likelihood.cell(weekday: weekday, month: month), highest: highest)
          }
          total(DayLikelihoodWording.total(of: likelihood, weekday: weekday))
        }
      }
      GridRow {
        Text(DayLikelihoodWording.allWeekdays(locale: locale))
          .font(.caption).foregroundStyle(.secondary)
          .fixedSize()
        ForEach(1...12, id: \.self) { month in
          total(DayLikelihoodWording.total(of: likelihood, month: month))
        }
        Color.clear.frame(width: 0, height: 0)
      }
    }
    .overlayPreferenceValue(HoveredSpotKey.self) { anchor in
      GeometryReader { geometry in
        if let anchor, let hovered, let content = tooltip(for: hovered) {
          let frame = geometry[anchor]
          PlacedTooltip(
            content: content, anchor: CGPoint(x: frame.midX, y: frame.minY),
            container: geometry.size)
        }
      }
    }
  }

  /// What the tooltip of a cell or total says: its name, its share and its days.
  private func tooltip(for spot: GridSpot) -> ChartTooltipContent? {
    let cell: DayGridCell? =
      switch (spot.weekday, spot.month) {
      case (0, let month): DayLikelihoodWording.total(of: likelihood, month: month)
      case (let weekday, 0): DayLikelihoodWording.total(of: likelihood, weekday: weekday)
      case (let weekday, let month): likelihood.cell(weekday: weekday, month: month)
      }
    guard let cell, cell.days > 0 else { return nil }
    let title =
      switch (spot.weekday, spot.month) {
      case (0, let month): DayLikelihoodWording.name(of: .month(month), locale: locale)
      case (let weekday, 0): DayLikelihoodWording.name(of: .weekday(weekday), locale: locale)
      case (let weekday, let month):
        DayLikelihoodWording.cellName(weekday: weekday, month: month, locale: locale)
      }
    return ChartTooltipContent(
      title: title,
      lines: [
        DayLikelihoodWording.share(cell.share, locale: locale),
        DayLikelihoodWording.days(cell.played, of: cell.days, locale: locale),
      ])
  }

  /// Says the spot that the pointer is on while it is on a view, and where it is.
  private func hovering(_ spot: GridSpot) -> some View {
    Color.clear
      .contentShape(Rectangle())
      .modifier(SpotHover(hovered: $hovered, spot: spot))
      .anchorPreference(key: HoveredSpotKey.self, value: .bounds) { hovered == spot ? $0 : nil }
  }

  /// A cell: its share on a rounded rectangle in the color of the share. A weekday of a month with
  /// no days counted is an outline with no number.
  @ViewBuilder private func cell(_ cell: DayGridCell?, highest: Double) -> some View {
    if let cell {
      let shade = Self.shade(cell.share, highest: highest)
      RoundedRectangle(cornerRadius: 3)
        .fill(
          cell.played == 0
            ? Color.secondary.opacity(0.08) : PlaysRamp.fill(shade, dark: colorScheme == .dark)
        )
        .frame(maxWidth: .infinity, minHeight: 24)
        .overlay {
          if cell.played > 0 {
            Text(DayLikelihoodWording.share(cell.share, locale: locale))
              .font(.caption2).monospacedDigit()
              .foregroundStyle(PlaysRamp.text(shade, dark: colorScheme == .dark))
              .minimumScaleFactor(0.7)
              .lineLimit(1)
          }
        }
        .overlay { hovering(GridSpot(weekday: cell.weekday, month: cell.month)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
          DayLikelihoodWording.cellName(weekday: cell.weekday, month: cell.month, locale: locale)
        )
        .accessibilityValue(
          DayLikelihoodWording.days(cell.played, of: cell.days, locale: locale))
    } else {
      RoundedRectangle(cornerRadius: 3)
        .strokeBorder(Color.secondary.opacity(0.2))
        .frame(maxWidth: .infinity, minHeight: 24)
        .accessibilityHidden(true)
    }
  }

  /// The share of a weekday or a month over all of the other, as text.
  @ViewBuilder private func total(_ cell: DayGridCell) -> some View {
    if cell.days > 0 {
      let name =
        cell.month > 0
        ? DayLikelihoodWording.name(of: .month(cell.month), locale: locale)
        : DayLikelihoodWording.name(of: .weekday(cell.weekday), locale: locale)
      Text(DayLikelihoodWording.share(cell.share, locale: locale))
        .font(.caption.bold()).monospacedDigit().foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .overlay { hovering(GridSpot(weekday: cell.weekday, month: cell.month)) }
        .accessibilityLabel(name)
        .accessibilityValue(DayLikelihoodWording.days(cell.played, of: cell.days, locale: locale))
    } else {
      Color.clear.frame(height: 0)
    }
  }
}

/// A cell of the grid, or a total: a weekday and a month, a weekday and 0 for the weekday over all
/// of the months, or 0 and a month for the month over all of the weekdays.
private struct GridSpot: Hashable {
  let weekday: Int
  let month: Int
}

/// Sets the spot that the pointer is on while it is on a view. tvOS has no pointer, so it does
/// nothing there.
private struct SpotHover: ViewModifier {
  @Binding var hovered: GridSpot?
  let spot: GridSpot

  func body(content: Content) -> some View {
    #if os(tvOS)
      content
    #else
      content.onHover { inside in
        if inside {
          hovered = spot
        } else if hovered == spot {
          hovered = nil
        }
      }
    #endif
  }
}

/// The bounds of the spot that the pointer is on.
private struct HoveredSpotKey: PreferenceKey {
  static let defaultValue: Anchor<CGRect>? = nil

  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = value ?? nextValue()
  }
}

//
//  AddedMonthsContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// The songs added in each month of a year (RFC 0008, Step 7), from values only: a bar for each
/// month with its songs added in bulk dotted, and a list of the months.
struct AddedMonthsContent: View {
  let months: AddedMonths?
  let years: [Int]
  let failure: String?
  let timeZone: TimeZone
  /// The raw value of an `AddedShow`.
  @Binding var show: String
  /// Whether the songs that are no longer in the library are left out.
  @Binding var inLibrary: Bool
  @Binding var selectedYear: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?
  var color = AddedView.defaultColor

  @Environment(\.locale) private var locale

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        AddedShowPicker(show: $show)
        InLibraryToggle(isOn: $inLibrary)
        if !years.isEmpty {
          Picker(selection: $selectedYear) {
            ForEach(years.reversed(), id: \.self) { Text(String($0)).tag($0) }
          } label: {
            Text("Year", bundle: #bundle, comment: "The label of the picker of the year shown.")
          }
          .fixedSize()
        }
        MarkdownButtons(copy: months != nil ? copy : nil, export: months != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let months {
        report(of: months)
      } else if failure == nil {
        NoSongsAddedView()
      }
    }
  }

  private func report(of months: AddedMonths) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(months.title(locale: locale)).font(.headline)
      Text(months.headline(locale: locale)).font(.callout)
      AddedBarChart(
        periods: months.months,
        axisName: String(
          localized: LocalizedStringResource(
            "Month", locale: locale, bundle: #bundle,
            comment: "The name of the axis of the months of a chart.")),
        key: { [locale] in AddedMonths.name(of: $0, locale: locale) },
        axisKeys: months.months.map { AddedMonths.name(of: $0, locale: locale) },
        axisLabel: { [locale] in AddedMonths.narrowName(of: $0, locale: locale) },
        partial: months.partialMonth,
        tooltip: { [locale, timeZone] in
          months.tooltip(for: $0, timeZone: timeZone, locale: locale)
        },
        color: color)
      if months.months.contains(where: { $0.bulkSongs > 0 }) {
        HStack(spacing: 8) {
          DottedSwatch(color: color).frame(width: 14, height: 14).accessibilityHidden(true)
          Text(AddedWording.bulkLegend(locale: locale))
        }
        .font(.caption)
      }
      List(months.pastMonths) { month in
        HStack(alignment: .firstTextBaseline) {
          Text(AddedMonths.name(of: month, locale: locale))
          Spacer()
          VStack(alignment: .trailing) {
            Text(month.songs.formatted(.songs.locale(locale)))
            if month.songs > 0 {
              Text(AddedWording.details(of: month, locale: locale))
                .font(.caption).foregroundStyle(.secondary)
            }
            if let bulk = AddedWording.bulk(of: month, locale: locale) {
              Text(bulk).font(.caption).foregroundStyle(.secondary)
            }
          }
          .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
      }
      VStack(alignment: .leading, spacing: 2) {
        ForEach(months.notes(timeZone: timeZone, locale: locale), id: \.self) { Text($0) }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }
}

private func sample(_ songs: [Int], bulk: [Int: Int] = [:], partialMonth: Int? = nil)
  -> AddedMonths
{
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = .gmt
  return AddedMonths(
    year: 2003,
    months: songs.enumerated().map { index, songs in
      MonthAdditions(
        month: index + 1,
        start: calendar.date(from: DateComponents(year: 2003, month: index + 1)) ?? .now,
        songs: songs, albums: songs / 12, newArtists: songs / 30, duration: songs * 240_000,
        bulkSongs: bulk[index + 1] ?? 0, bulkDays: bulk[index + 1] == nil ? 0 : 1)
    }, partialMonth: partialMonth, firstMonth: 1)
}

#Preview("A bulk month") {
  AddedMonthsContent(
    months: sample(
      [3_900, 120, 80, 0, 45, 160, 90, 30, 0, 210, 75, 60], bulk: [1: 3_700, 10: 120]),
    years: [2003, 2004], failure: nil, timeZone: .gmt, show: .constant("months"),
    inLibrary: .constant(false),
    selectedYear: .constant(2003), copy: {}, export: {}
  )
  .padding()
}

#Preview("Not over") {
  AddedMonthsContent(
    months: sample([40, 120, 80, 10, 45, 160, 90, 30, 0, 21, 75, 0], partialMonth: 11),
    years: [2003], failure: nil, timeZone: .gmt, show: .constant("months"),
    inLibrary: .constant(false),
    selectedYear: .constant(2003), copy: nil, export: nil, color: .teal
  )
  .padding()
}

#Preview("Nothing added") {
  AddedMonthsContent(
    months: nil, years: [], failure: nil, timeZone: .gmt, show: .constant("months"),
    inLibrary: .constant(false),
    selectedYear: .constant(0), copy: nil, export: nil)
}

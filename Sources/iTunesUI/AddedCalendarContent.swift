//
//  AddedCalendarContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// The days of a year as a calendar colored by the songs added (RFC 0008, Step 7), from values
/// only. The days added in bulk are left out of the colors, which they would flatten, and have a
/// glyph, so that they are not told by color alone.
struct AddedCalendarContent: View {
  let calendar: AddedCalendar?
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

  /// The glyph of a day added in bulk.
  static let bulkSymbol = "shippingbox.fill"

  /// How strong the color of a day is: faint for one song, and full for the busiest day that is
  /// not added in bulk. It is never clear, so a day with a song is not taken for one with none.
  static func opacity(songs: Int, busiest: Int) -> Double {
    0.15 + 0.85 * PlaysRamp.shade(plays: songs, busiest: busiest)
  }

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
        MarkdownButtons(
          copy: calendar != nil ? copy : nil, export: calendar != nil ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if let calendar, !calendar.days.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text(calendar.title(locale: locale)).font(.headline)
          CalendarGrid(
            dates: calendar.days.map(\.date), year: calendar.year, timeZone: timeZone,
            cell: { cell($0, in: calendar) },
            label: { calendar.description(of: $0, timeZone: timeZone, locale: locale) },
            hover: { calendar.hover(for: $0, timeZone: timeZone, locale: locale) })
          legend(of: calendar)
          notes(of: calendar)
        }
      } else if failure == nil {
        NoSongsAddedView()
      }
    }
  }

  /// A day: the color of its songs, the glyph when they were added in bulk, an outlined cell when
  /// there are none, and a faint cell when it has not happened yet.
  private func cell(_ index: Int, in calendar: AddedCalendar) -> some View {
    let day = calendar.days[index]
    let shape = RoundedRectangle(cornerRadius: 2)
    return Group {
      if calendar.isFuture(index) {
        shape.fill(Color.secondary.opacity(0.04))
      } else if day.bulk {
        shape.fill(DottedFill.base(color)).overlay { BulkGlyph() }
      } else if day.songs > 0 {
        shape.fill(
          color.opacity(Self.opacity(songs: day.songs, busiest: calendar.busiestDay)))
      } else {
        shape.fill(Color.secondary.opacity(0.08))
          .overlay(shape.stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
      }
    }
    .overlay { if index == calendar.partialDay { shape.stroke(Color.primary, lineWidth: 1.5) } }
  }

  /// A day with none, the colors of the songs, and the glyph of a day added in bulk.
  private func legend(of calendar: AddedCalendar) -> some View {
    let shape = RoundedRectangle(cornerRadius: 2)
    return VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 12) {
        HStack(spacing: 4) {
          shape.fill(Color.secondary.opacity(0.08))
            .overlay(shape.stroke(Color.secondary.opacity(0.35), lineWidth: 0.5))
            .frame(width: 14, height: 14)
          Text(
            "Nothing added", bundle: #bundle,
            comment: "The legend of a day of the calendar when no songs were added to the library.")
        }
        if calendar.busiestDay > 0 {
          HStack(spacing: 4) {
            Text(1.formatted(.number.locale(locale)))
            LinearGradient(
              colors: (0...10).map {
                color.opacity(
                  Self.opacity(songs: $0 * calendar.busiestDay / 10, busiest: calendar.busiestDay))
              },
              startPoint: .leading, endPoint: .trailing
            )
            .frame(width: 100, height: 10).clipShape(.capsule)
            Text(
              "Up to \(calendar.busiestDay.formatted(.songs.locale(locale))) in a day",
              bundle: #bundle,
              comment:
                "After the scale of the colors of the calendar of the songs added. The variable is the most songs added on a day not in bulk, such as 40 songs."
            )
          }
        }
      }
      if !calendar.bulkDays.isEmpty {
        HStack(spacing: 4) {
          shape.fill(DottedFill.base(color)).overlay { BulkGlyph() }.frame(width: 14, height: 14)
          Text(AddedWording.bulkLegend(locale: locale))
        }
      }
    }
    .font(.caption2)
    .accessibilityHidden(true)
  }

  private func notes(of calendar: AddedCalendar) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(
        calendar.notes(timeZone: timeZone, locale: locale)
          + AddedWording.calendarNotes(locale: locale), id: \.self
      ) { Text($0) }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// The glyph of a day added in bulk, which fits the cell it is on.
private struct BulkGlyph: View {
  var body: some View {
    Image(systemName: AddedCalendarContent.bulkSymbol)
      .resizable().scaledToFit()
      .foregroundStyle(.primary)
      .scaleEffect(0.65)
      .accessibilityHidden(true)
  }
}

private func sample(bulk: Bool = true) -> AddedCalendar {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = .gmt
  let start = gregorian.date(from: DateComponents(year: 2004, month: 1, day: 1)) ?? .now
  let days = (0..<366).map { index -> AddedDay in
    let date = gregorian.date(byAdding: .day, value: index, to: start) ?? start
    if bulk, index == 3 || index == 40 {
      return AddedDay(date: date, songs: index == 3 ? 3_700 : 412, albums: 30, bulk: true)
    }
    let songs = index % 9 == 0 ? (index * 5) % 40 + 1 : 0
    return AddedDay(date: date, songs: songs, albums: songs > 0 ? 1 : 0)
  }
  return AddedCalendar(year: 2004, days: days, partialDay: bulk ? nil : 300)
}

#Preview("With bulk days") {
  AddedCalendarContent(
    calendar: sample(), years: [2003, 2004], failure: nil, timeZone: .gmt,
    show: .constant("calendar"), inLibrary: .constant(false), selectedYear: .constant(2004),
    copy: {}, export: {}
  )
  .padding()
}

#Preview("Not over") {
  AddedCalendarContent(
    calendar: sample(bulk: false), years: [2004], failure: nil, timeZone: .gmt,
    show: .constant("calendar"), inLibrary: .constant(false), selectedYear: .constant(2004),
    copy: nil, export: nil,
    color: .teal
  )
  .padding()
}

#Preview("Nothing added") {
  AddedCalendarContent(
    calendar: nil, years: [], failure: nil, timeZone: .gmt, show: .constant("calendar"),
    inLibrary: .constant(false),
    selectedYear: .constant(0), copy: nil, export: nil)
}

//
//  AddedOnThisDateContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI
import iTunesArchive

/// The songs added on a date in each year, with the albums they are on (RFC 0008, Step 7), from
/// values only.
struct AddedOnThisDateContent: View {
  let date: OnThisDate
  let years: [DateAdditions]
  /// Whether the archive has any songs with a date added.
  let anyAdded: Bool
  let failure: String?
  /// The raw value of an `AddedShow`.
  @Binding var show: String
  /// Whether the songs that are no longer in the library are left out.
  @Binding var inLibrary: Bool
  @Binding var month: Int
  @Binding var day: Int
  let copy: (() -> Void)?
  let export: (() -> Void)?

  @Environment(\.locale) private var locale

  /// An album row is of a year and of an album. The same album can be in more than one year, so the
  /// year is part of what tells a row apart.
  struct Row: Identifiable, Hashable {
    let year: Int
    let album: AddedAlbum
    var id: [Int] { [year, album.id] }
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        AddedShowPicker(show: $show)
        InLibraryToggle(isOn: $inLibrary)
        MonthDayPickers(date: date, month: $month, day: $day)
        MarkdownButtons(copy: anyAdded ? copy : nil, export: anyAdded ? export : nil)
      }
      if let failure {
        Text(failure).foregroundStyle(.red)
      }
      if !anyAdded {
        if failure == nil {
          NoSongsAddedView()
        }
      } else {
        VStack(alignment: .leading, spacing: 8) {
          Text(AddedOnThisDateWording.title(date, locale: locale)).font(.headline)
          if years.isEmpty {
            ContentUnavailableView {
              Label {
                Text(AddedOnThisDateWording.nothingAdded(locale: locale))
              } icon: {
                Image(systemName: "calendar")
              }
            }
          } else {
            list
          }
          VStack(alignment: .leading, spacing: 2) {
            ForEach(AddedOnThisDateWording.notes(locale: locale), id: \.self) { Text($0) }
          }
          .font(.caption)
          .foregroundStyle(.secondary)
        }
      }
    }
  }

  private var list: some View {
    List {
      ForEach(years.reversed()) { year in
        Section {
          ForEach(year.albums.map { Row(year: year.year, album: $0) }) { row in
            HStack(alignment: .firstTextBaseline) {
              VStack(alignment: .leading) {
                Text(row.album.title)
                if let artist = row.album.artist {
                  Text(artist).font(.caption).foregroundStyle(.secondary)
                }
              }
              Spacer()
              Text(row.album.songs.formatted(.songs.locale(locale))).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
          }
          if let shown = AddedOnThisDateWording.shown(of: year, locale: locale) {
            Text(shown).font(.caption).foregroundStyle(.secondary)
          }
        } header: {
          HStack {
            Text(AddedOnThisDateWording.heading(of: year, locale: locale)).font(.headline)
              .monospacedDigit()
            Spacer()
            if year.bulk {
              Label {
                Text(AddedWording.inBulk(locale: locale))
              } icon: {
                Image(systemName: AddedCalendarContent.bulkSymbol)
              }
              .font(.caption)
              .foregroundStyle(.secondary)
            }
          }
        }
      }
    }
  }
}

private let sample = [
  DateAdditions(
    year: 2003, songs: 412, albumCount: 31,
    albums: (0..<10).map {
      AddedAlbum(id: $0, title: "Album \($0 + 1)", artist: "Artist", songs: 20 - $0)
    }, bulk: true),
  DateAdditions(
    year: 2009, songs: 24, albumCount: 2,
    albums: [
      AddedAlbum(id: 20, title: "Kind of Blue", artist: "Miles Davis", songs: 14),
      AddedAlbum(id: 21, title: "Now That's What I Call Music", songs: 10),
    ]),
]

#Preview("Two years") {
  AddedOnThisDateContent(
    date: OnThisDate(month: 12, day: 20, in: .gmt), years: sample, anyAdded: true, failure: nil,
    show: .constant("onThisDate"), inLibrary: .constant(false), month: .constant(12),
    day: .constant(20), copy: {}, export: {}
  )
  .padding()
}

#Preview("Nothing on this date") {
  AddedOnThisDateContent(
    date: OnThisDate(month: 2, day: 29, in: .gmt), years: [], anyAdded: true, failure: nil,
    show: .constant("onThisDate"), inLibrary: .constant(false), month: .constant(2),
    day: .constant(29), copy: {}, export: {}
  )
  .padding()
}

#Preview("Nothing added") {
  AddedOnThisDateContent(
    date: OnThisDate(month: 12, day: 20, in: .gmt), years: [], anyAdded: false, failure: nil,
    show: .constant("onThisDate"), inLibrary: .constant(false), month: .constant(12),
    day: .constant(20), copy: nil,
    export: nil)
}

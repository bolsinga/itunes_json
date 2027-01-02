//
//  RankedItemRow.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import SwiftUI
import iTunesArchive

/// A row of a ranking: its place, its name with its artist or album, and its plays and play time,
/// the measure first. The Top and Summary reports show them.
struct RankedItemRow: View {
  let item: RankedItem
  let measure: TopMeasure
  /// Whether the play time is in days, hours and minutes, as the Summary report has it, and not
  /// in hours and minutes.
  var inDays = false

  @Environment(\.locale) private var locale

  var body: some View {
    HStack {
      Text(item.rank.formatted(.number.locale(locale))).monospacedDigit()
        .foregroundStyle(.secondary)
      VStack(alignment: .leading) {
        Text(item.title)
        if let detail = ReportWording.detail(artist: item.artist, album: item.album, locale: locale)
        {
          Text(detail).font(.caption).foregroundStyle(.secondary)
        }
      }
      Spacer()
      VStack(alignment: .trailing) {
        let plays = Text(item.plays.formatted(.number.locale(locale)))
        let time = Text(
          inDays
            ? item.playTime.formatted(.playTime.locale(locale))
            : item.formattedPlayTime(locale: locale))
        switch measure {
        case .through:
          // The times the album was played through. Its songs' play time is not read.
          plays
        case .plays:
          plays
          time.font(.caption).foregroundStyle(.secondary)
        case .time:
          time
          plays.font(.caption).foregroundStyle(.secondary)
        }
      }
      .monospacedDigit()
    }
  }
}

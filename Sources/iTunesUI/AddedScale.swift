//
//  AddedScale.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// The scale of the chart of the songs added each year (RFC 0008, Step 7). The days added in bulk
/// can make a year much taller than the others, which then cannot be read. Such a year is cut: the
/// scale is set by the songs that were not added in bulk, and the bar of a cut year stops near the
/// top with a break mark and its real number.
struct AddedScale: Equatable {
  /// A year is cut when it is more than this many times the songs of the scale.
  static let cutAbove = 1.5
  /// How high a cut bar is drawn, as a share of the songs of the scale.
  static let cutHeight = 1.1
  /// The top of the axis, as a share of the songs of the scale, with room for the number.
  static let top = 1.3

  /// The most songs that a year added not in bulk, which the scale is set by.
  let songs: Int
  /// The years that are cut.
  let cut: Set<Int>

  /// The scale of the years, or nil when no year is cut, so that the chart scales itself.
  init?(_ years: [YearAdditions]) {
    let songs = years.map { $0.songs - $0.bulkSongs }.max() ?? 0
    guard songs > 0 else { return nil }
    let limit = Double(songs) * Self.cutAbove
    let cut = Set(years.filter { Double($0.songs) > limit }.map(\.year))
    guard !cut.isEmpty else { return nil }
    self.songs = songs
    self.cut = cut
  }

  /// The top of the axis.
  var axisTop: Double { Double(songs) * Self.top }

  /// The height that the bar of a year is drawn to.
  func height(of year: YearAdditions) -> Double {
    cut.contains(year.year) ? Double(songs) * Self.cutHeight : Double(year.songs)
  }
}

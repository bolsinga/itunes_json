//
//  AddedScale.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import iTunesArchive

/// A year or a month of the songs added, which is a bar of a chart of them (RFC 0008, Step 7). Its
/// `id` is the year or the month.
protocol AddedPeriod: Identifiable where ID == Int {
  var songs: Int { get }
  /// The albums whose first song was added in the period.
  var albums: Int { get }
  /// The artists whose first song was added in the period.
  var newArtists: Int { get }
  /// The length of the songs added, in milliseconds.
  var duration: Int { get }
  /// The songs of `songs` that were added on a day in bulk.
  var bulkSongs: Int { get }
  /// The days of the period that songs were added in bulk on.
  var bulkDays: Int { get }
}

extension YearAdditions: AddedPeriod {}
extension MonthAdditions: AddedPeriod {}

/// The scale of a chart of the songs added (RFC 0008, Step 7). The days added in bulk can make a
/// period much taller than the others, which then cannot be read. Such a period is cut: the scale
/// is set by the songs that were not added in bulk, and the bar of a cut period stops near the top
/// with a break mark and its real number.
struct AddedScale: Equatable {
  /// A period is cut when it is more than this many times the songs of the scale.
  static let cutAbove = 1.5
  /// How high a cut bar is drawn, as a share of the songs of the scale.
  static let cutHeight = 1.1
  /// The top of the axis, as a share of the songs of the scale, with room for the number.
  static let top = 1.3

  /// The most songs that a period added not in bulk, which the scale is set by.
  let songs: Int
  /// The `id`s of the periods that are cut.
  let cut: Set<Int>

  /// The scale of the periods, or nil when none is cut, so that the chart scales itself.
  init?(_ periods: [some AddedPeriod]) {
    let songs = periods.map { $0.songs - $0.bulkSongs }.max() ?? 0
    guard songs > 0 else { return nil }
    let limit = Double(songs) * Self.cutAbove
    let cut = Set(periods.filter { Double($0.songs) > limit }.map(\.id))
    guard !cut.isEmpty else { return nil }
    self.songs = songs
    self.cut = cut
  }

  /// The top of the axis.
  var axisTop: Double { Double(songs) * Self.top }

  /// The height that the bar of a period is drawn to.
  func height(of period: some AddedPeriod) -> Double {
    cut.contains(period.id) ? Double(songs) * Self.cutHeight : Double(period.songs)
  }
}

//
//  AddedPeriod.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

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

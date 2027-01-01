//
//  ListeningSummaryWording.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// The words of a `ListeningSummary` in Markdown. `tunes report` has English ones, and the
/// window's Summary report has the ones of its locale, so both share the layout.
package protocol ListeningSummaryWording {
  /// The heading, such as "Listening report, March 2026".
  func title(of period: PlayPeriod) -> String
  /// "Plays: 1,207".
  func plays(_ plays: Int) -> String
  /// "Play time: 1h 6m".
  func playTime(milliseconds: Int) -> String
  /// "Artists: 2".
  func artists(_ artists: Int) -> String
  /// The albums played through in order, or why they are not known.
  func playedThrough(albums: Int, times: Int, window: PlayedThroughWindow, period: PlayPeriod)
    -> String
  /// The heading of the table of the albums played through the most times.
  var topAlbums: String { get }
  /// The heading of the table of the most played artists.
  var topArtists: String { get }
  /// The heading of the table of the albums of the songs from `year` played through the most.
  func topAlbums(from year: Int) -> String
  /// What the table of the artists says when it has no rows.
  var noPlays: String { get }
  /// What a table of the albums says when it has no rows.
  var noAlbumsPlayedThrough: String { get }
  var rankColumn: String { get }
  var albumColumn: String { get }
  var artistColumn: String { get }
  var playsColumn: String { get }
  var playTimeColumn: String { get }
  /// The heading of the column of the times each album was played through.
  var playedThroughColumn: String { get }
  /// The artist of a compilation.
  var variousArtists: String { get }
  func number(_ value: Int) -> String
  /// A play time in a table, such as "1h 2m".
  func duration(milliseconds: Int) -> String
}

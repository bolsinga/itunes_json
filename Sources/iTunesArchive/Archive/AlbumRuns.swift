//
//  AlbumRuns.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation

/// The runs of an album in the sessions (RFC 0008, Step 6): how often its songs are played one
/// after another, and how often in the album's order.
package struct AlbumRuns: Sendable, Hashable, Identifiable {
  /// The index of the album in the history.
  package var id: Int
  package var title: String
  /// The artist of the album, or nil for a compilation.
  package var artist: String?
  /// The tracks of all of its discs, or 0 when they are not known.
  package var trackCount: Int
  /// Its runs, and those in order, shuffled, and in order through most of the album.
  package var runs: Int
  package var inOrder: Int
  package var shuffled: Int
  package var whole: Int
  /// The songs played in its runs.
  package var songs: Int
  /// When its latest run started.
  package var latest: Date

  package init(
    id: Int, title: String, artist: String?, trackCount: Int, runs: Int, inOrder: Int,
    shuffled: Int, whole: Int, songs: Int, latest: Date
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.trackCount = trackCount
    self.runs = runs
    self.inOrder = inOrder
    self.shuffled = shuffled
    self.whole = whole
    self.songs = songs
    self.latest = latest
  }

  /// The share, 0 to 1, of its runs that are in order.
  package var inOrderShare: Double { runs > 0 ? Double(inOrder) / Double(runs) : 0 }
  /// The share, 0 to 1, of its runs that are shuffled.
  package var shuffledShare: Double { runs > 0 ? Double(shuffled) / Double(runs) : 0 }
}

//
//  ArchiveCounts.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// What a person sees of an archive. Songs that are another copy of a song under a new persistent
/// ID (the `successors` table, RFC 0005) are not counted. The counts also say which version of the
/// file they are of, so an archive that is made again with the same counts is not equal to them.
package struct ArchiveCounts: Sendable, Hashable {
  package var artists: Int
  package var songs: Int
  package var albums: Int
  /// How often songs were played.
  package var plays: Int
  /// The file that was counted, which `ArchiveStore.counts()` gives.
  package var version: ArchiveVersion?

  package init(
    artists: Int, songs: Int, albums: Int, plays: Int, version: ArchiveVersion? = nil
  ) {
    self.artists = artists
    self.songs = songs
    self.albums = albums
    self.plays = plays
    self.version = version
  }
}

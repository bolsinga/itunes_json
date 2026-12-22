//
//  RankedItem.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

package struct RankedItem: Sendable, Hashable, Identifiable {
  /// Identity for a list. It is not shown.
  package var id: Int
  package var rank: Int
  /// The artist, album or song name.
  package var title: String
  /// For an album that is not a compilation, and for a song.
  package var artist: String?
  /// For a song.
  package var album: String?
  package var plays: Int
  /// The milliseconds the songs were played: the sum of the duration of every play. It is the
  /// song's current duration times its plays, since the archive keeps one duration per song.
  package var playTime: Int

  package init(
    id: Int, rank: Int, title: String, artist: String? = nil, album: String? = nil, plays: Int,
    playTime: Int = 0
  ) {
    self.id = id
    self.rank = rank
    self.title = title
    self.artist = artist
    self.album = album
    self.plays = plays
    self.playTime = playTime
  }

  /// The play time as hours and minutes, with the seconds left off. For example "1h 2m".
  package func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

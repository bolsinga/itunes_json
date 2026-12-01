//
//  Track+PrecomposedNames.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/29/26.
//

import Foundation

extension String {
  /// The string with its accents precomposed: Unicode normalization form C, which only combines
  /// what Unicode defines as the same text (canonical equivalence), and leaves compatibility forms
  /// such as ligatures alone. Swift's `==` cannot tell the two forms apart, but SQLite, JSON and
  /// Java do, so a name that is stored decomposed does not match the same name stored precomposed.
  package var precomposed: String {
    // Most names are ASCII, which has nothing to combine.
    guard !utf8.allSatisfy({ $0 < 0x80 }) else { return self }
    return precomposedStringWithCanonicalMapping
  }
}

extension Track {
  /// The names that things are joined by, with their accents precomposed: the song name, the album,
  /// the artist and the album artist. The sort names are left as they are, and so is every other
  /// field, including the location, whose bytes the file system needs exactly.
  package var namesPrecomposed: Track {
    var track = self
    track.name = name.precomposed
    track.album = album?.precomposed
    track.artist = artist?.precomposed
    track.albumArtist = albumArtist?.precomposed
    return track
  }
}

//
//  Track+Catalog.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/30/23.
//

import Foundation

/// What the archive reads from a `Track` for its catalog (RFC 0005, "Catalog rules").
extension Track {
  /// The artist of the track, or else its album artist, with the sort name that goes with it.
  package var artistName: SortableName? {
    guard let name = (artist ?? albumArtist ?? nil) else { return nil }
    return SortableName(name: name, sorted: (sortArtist ?? sortAlbumArtist) ?? "")
  }

  package var songPersistentID: String {
    String(persistentID)
  }

  package var songComposer: String {
    composer ?? ""
  }

  package var songComments: String {
    comments ?? ""
  }

  package var songGenre: String {
    genre ?? ""
  }

  package var songName: SortableName {
    SortableName(name: name, sorted: sortName ?? "")
  }

  package var albumDiscCount: Int {
    discCount.positive ?? 1
  }

  package var albumDiscNumber: Int {
    discNumber.positive ?? 1
  }

  package var albumIsCompilation: Int {
    if let compilation {
      return compilation ? 1 : 0
    }
    return 0
  }
}

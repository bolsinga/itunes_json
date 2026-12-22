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

  var songPersistentID: String {
    String(persistentID)
  }

  var songComposer: String {
    composer ?? ""
  }

  var songComments: String {
    comments ?? ""
  }

  var songGenre: String {
    genre ?? ""
  }

  var songName: SortableName {
    SortableName(name: name, sorted: sortName ?? "")
  }

  var albumDiscCount: Int {
    discCount.positive ?? 1
  }

  var albumDiscNumber: Int {
    discNumber.positive ?? 1
  }

  var albumIsCompilation: Int {
    if let compilation {
      return compilation ? 1 : 0
    }
    return 0
  }
}

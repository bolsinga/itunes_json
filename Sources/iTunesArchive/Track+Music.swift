//
//  Track+Music.swift
//
//
//  Created by Greg Bolsinga on 12/30/23.
//

import Foundation

extension Track {
  fileprivate var isPodcast: Bool {
    guard let podcast else { return false }
    return podcast
  }

  fileprivate var isVoiceMemo: Bool {
    (trackCount == nil && album != nil && kind != nil && album == "Voice Memos"
      && kind == "AAC audio file")
  }

  fileprivate var isATVShow: Bool {
    guard let tVShow else { return false }
    return tVShow
  }

  fileprivate var isRemoteNoKindNoTime: Bool {
    guard kind == nil else { return false }
    guard let totalTime, totalTime == 0 else { return false }
    guard let trackType, trackType == "Remote" else { return false }
    return true
  }

  /// Whether a kind of file can be music. It depends on the kind alone, and a missing kind and an
  /// empty one are the same here. Every library has a few kinds and many tracks, so a filter of
  /// many tracks works this out once for each kind (`Array<Track>.music`).
  package static func isMusicKind(_ kind: String?) -> Bool {
    let kind: String = kind?.lowercased() ?? ""
    guard !kind.contains(" app") else { return false }
    guard !kind.contains("book") else { return false }
    guard !kind.contains("video") else { return false }
    guard !kind.contains("pdf") else { return false }
    guard !kind.contains("itunes lp") else { return false }
    guard !kind.contains("itunes extras") else { return false }
    guard !kind.contains("internet audio stream") else { return false }
    guard kind != "quicktime movie file" else { return false }
    return true
  }

  /// The checks of `isMusic` that are not of the kind alone, with the answer for the kind.
  fileprivate func isMusic(kindIsMusic: Bool) -> Bool {
    guard !isPodcast else { return false }
    guard !isVoiceMemo else { return false }
    guard !isATVShow else { return false }
    guard kindIsMusic else { return false }
    guard artistName != nil else { return false }
    guard !isRemoteNoKindNoTime else { return false }

    return true
  }

  package var isMusic: Bool {
    isMusic(kindIsMusic: Self.isMusicKind(kind))
  }
}

extension Array where Element == Track {
  /// The tracks that are music, in their order. It is `filter(\.isMusic)`, except that the kind
  /// of each track is worked out once for each distinct kind.
  package var music: [Track] {
    var kinds = [String: Bool]()
    return filter { track in
      let key = track.kind ?? ""
      let kindIsMusic: Bool
      if let known = kinds[key] {
        kindIsMusic = known
      } else {
        kindIsMusic = Track.isMusicKind(track.kind)
        kinds[key] = kindIsMusic
      }
      return track.isMusic(kindIsMusic: kindIsMusic)
    }
  }
}

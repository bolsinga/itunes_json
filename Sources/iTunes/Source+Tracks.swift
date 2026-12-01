//
//  Source+Tracks.swift
//
//
//  Created by Greg Bolsinga on 12/7/23.
//

import Foundation
import iTunesArchive

/// Thrown when the framework behind a `Source` does not exist on this platform.
private enum SourceError: Error {
  case itunesNotAvailable
  case musicKitNotAvailable
}

extension Source {
  func gather(reduce: Bool) async throws -> [Track] {
    try await gather().compactMap { reduce ? $0.reducedTrack : $0 }.map {
      $0.duplicateAndEmptyFieldsRemoved.namesPrecomposed
    }
  }

  private func gather() async throws -> [Track] {
    switch self {
    case .itunes:
      #if canImport(iTunesLibrary)
        return try Track.gatherAllTracks()
      #else
        throw SourceError.itunesNotAvailable
      #endif
    case .musickit:
      #if canImport(MusicKit)
        return try await Track.gatherWithMusicKit()
      #else
        throw SourceError.musicKitNotAvailable
      #endif
    }
  }
}

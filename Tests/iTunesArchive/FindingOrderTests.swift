//
//  FindingOrderTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// Two albums that are the same but for the compilation flag are two album rows, so their
/// findings have an order that does not depend on the order of a dictionary.
struct FindingOrderTests {
  private func track(
    id: UInt, name: String = "Song", trackNumber: Int = 1, compilation: Bool,
    artist: String = "Band"
  ) -> Track {
    Track(
      album: "Hits", albumArtist: "Various Artists", artist: artist, compilation: compilation,
      name: name, persistentID: id, trackCount: 2, trackNumber: trackNumber)
  }

  @Test func theCompilationFlagFindingsAreInTheOrderOfTheFlag() {
    // No flag with Various Artists, and a flag with one artist.
    let tracks = [
      track(id: 1, compilation: false), track(id: 2, compilation: false, artist: "Other"),
      track(id: 3, compilation: true), track(id: 4, compilation: true),
    ]
    for ordered in [tracks, tracks.reversed(), [tracks[2], tracks[0], tracks[3], tracks[1]]] {
      let details = ordered.compilationFlagFindings.map(\.detail)
      #expect(details.count == 2)
      #expect(details.first?.contains("compilation=false") == true)
      #expect(details.last?.contains("compilation=true") == true)
    }
  }

  @Test func theDuplicateTrackNumberFindingsAreInTheOrderOfTheFlag() {
    let tracks = [
      track(id: 1, name: "A", compilation: false), track(id: 2, name: "B", compilation: false),
      track(id: 3, name: "C", compilation: true), track(id: 4, name: "D", compilation: true),
    ]
    for ordered in [tracks, tracks.reversed(), [tracks[2], tracks[0], tracks[3], tracks[1]]] {
      let details = ordered.duplicateTrackNumberFindings.map(\.detail)
      #expect(details.count == 2)
      #expect(details.first?.contains("[1]") == true)
      #expect(details.last?.contains("[3]") == true)
    }
  }
}

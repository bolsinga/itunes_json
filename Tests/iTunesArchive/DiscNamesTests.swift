//
//  DiscNamesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct DiscNamesTests {
  private func track(
    id: UInt, album: String, artist: String = "The Beatles", discCount: Int = 2,
    discNumber: Int = 1
  ) -> Track {
    Track(
      album: album, artist: artist, discCount: discCount, discNumber: discNumber,
      name: "Song \(id)", persistentID: id, trackCount: 2)
  }

  @Test func discsThatHaveTheirNumberInTheirNameAreLogged() {
    let tracks = [
      track(id: 1, album: "The Beatles (White Album) [Disc 1]", discNumber: 1),
      track(id: 2, album: "The Beatles (White Album) [Disc 1]", discNumber: 1),
      track(id: 3, album: "The Beatles (White Album) [Disc 2]", discNumber: 2),
    ]
    let findings = tracks.discNameFindings
    #expect(findings.count == 1)
    #expect(findings[0].code == .discNameMismatch)
    #expect(findings[0].persistentID == nil)
    #expect(
      findings[0].detail
        == "album=The Beatles (White Album) owner=The Beatles names=\"The Beatles (White Album) [Disc 1]\" (discNumbers=1 discCounts=2 tracks=2) \"The Beatles (White Album) [Disc 2]\" (discNumbers=2 discCounts=2 tracks=1)"
    )
  }

  @Test func eachKindOfMarkerIsTheSameAlbum() {
    for names in [
      ["Live", "Live (CD 2)"],
      ["Live (Disc 1 of 2)", "Live (Disc 2 of 2)"],
      ["Live - Disc One", "Live - Disc Two"],
      ["Live: disc 1", "Live: disc 2"],
      ["Live [Disk 1]", "Live [Disk 2]"],
    ] {
      let tracks = [
        track(id: 1, album: names[0], discNumber: 1), track(id: 2, album: names[1], discNumber: 2),
      ]
      #expect(tracks.discNameFindings.count == 1, "\(names)")
      #expect(tracks.discNameFindings.first?.detail.hasPrefix("album=Live owner=") == true)
    }
  }

  @Test func discsWithTheSameNameAreNotLogged() {
    let tracks = [
      track(id: 1, album: "The Beatles", discNumber: 1),
      track(id: 2, album: "The Beatles", discNumber: 2),
    ]
    #expect(tracks.discNameFindings.isEmpty)
  }

  @Test func oneNameWithAMarkerAndNoOtherDiscIsNotLogged() {
    let tracks = [track(id: 1, album: "Live [Disc 2]", discCount: 1, discNumber: 1)]
    #expect(tracks.discNameFindings.isEmpty)
  }

  @Test func aDiscWordThatIsNotAMarkerIsNotOne() {
    let tracks = [
      track(id: 1, album: "Disc Jockey", discNumber: 1),
      track(id: 2, album: "Disc Jockey Two", discNumber: 2),
      track(id: 3, album: "Compact Disc 2 Remix", discNumber: 1),
      track(id: 4, album: "Compact", discNumber: 1),
    ]
    #expect(tracks.discNameFindings.isEmpty)
  }

  @Test func albumsOfDifferentOwnersAreNotTheSameAlbum() {
    let tracks = [
      track(id: 1, album: "Greatest Hits [Disc 1]", artist: "A"),
      track(id: 2, album: "Greatest Hits [Disc 2]", artist: "B"),
    ]
    #expect(tracks.discNameFindings.isEmpty)
  }

  @Test func findingsAreInTheOrderOfOwnerAndName() {
    let tracks = [
      track(id: 1, album: "Z [Disc 1]", artist: "B"),
      track(id: 2, album: "Z [Disc 2]", artist: "B"),
      track(id: 3, album: "Y [Disc 1]", artist: "B"), track(id: 4, album: "Y (CD 2)", artist: "B"),
      track(id: 5, album: "X [Disc 1]", artist: "A"),
      track(id: 6, album: "X [Disc 2]", artist: "A"),
    ]
    #expect(
      tracks.discNameFindings.map { String($0.detail.prefix(while: { $0 != "\"" }).dropLast(0)) }
        .map { $0.split(separator: " ").prefix(2).joined(separator: " ") }
        == ["album=X owner=A", "album=Y owner=B", "album=Z owner=B"])
  }
}

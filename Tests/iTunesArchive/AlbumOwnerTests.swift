//
//  AlbumOwnerTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct AlbumOwnerTests {
  private func track(
    id: UInt, album: String = "Album", artist: String? = "Artist", albumArtist: String? = nil,
    sortAlbumArtist: String? = nil, compilation: Bool? = nil, trackCount: Int = 2,
    discCount: Int = 1, discNumber: Int = 1
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, compilation: compilation,
      discCount: discCount, discNumber: discNumber, name: "Song \(id)", persistentID: id,
      sortAlbumArtist: sortAlbumArtist, trackCount: trackCount)
  }

  @Test func albumArtistOwns() {
    let owner = track(
      id: 1, albumArtist: "Band", sortAlbumArtist: "Band, The", compilation: true
    ).albumOwner
    #expect(owner.name == SortableName(name: "Band", sorted: "Band, The"))
  }

  @Test func emptyAlbumArtistIsIgnored() {
    let owner = track(id: 1, albumArtist: "").albumOwner
    #expect(owner.name.name == "Artist")
  }

  @Test func compilationFallback() {
    let owner = track(id: 1, compilation: true).albumOwner
    #expect(owner.name.name == "Various Artists")
  }

  @Test func trackArtistOwns() {
    let owner = track(id: 1, artist: nil, albumArtist: nil).albumOwner
    #expect(owner.name == SortableName())
    #expect(track(id: 2).albumOwner.name.name == "Artist")
  }

  @Test func variousArtistsAlbumArtistMatchesFallback() {
    let explicit = track(id: 1, albumArtist: "Various Artists", compilation: true)
    let fallback = track(id: 2, compilation: true)
    #expect(explicit.albumIdentity == fallback.albumIdentity)
    #expect([explicit, fallback].albumSplitFindings.isEmpty)
  }

  @Test func partialAlbumArtistCompilationSplits() {
    let tracks = [
      track(id: 1, artist: "A", albumArtist: "Various Artists", compilation: true),
      track(id: 2, artist: "B", compilation: true),
      track(id: 3, artist: "C", albumArtist: "Compilers", compilation: true),
    ]
    let findings = tracks.albumSplitFindings
    #expect(findings.count == 1)
    #expect(findings[0].code == .albumSplit)
    #expect(findings[0].persistentID == nil)
    #expect(findings[0].detail.contains("reasons=compilationOwnersDiffer"))
  }

  @Test func countDisagreementSplits() {
    let tracks = [
      track(id: 1), track(id: 2), track(id: 3, trackCount: 3), track(id: 4, discCount: 2),
      track(id: 5, compilation: false),
    ]
    let findings = tracks.albumSplitFindings
    #expect(findings.count == 1)
    let detail = findings[0].detail
    #expect(detail.contains("album=Album discNumber=1 reasons=sameOwnerDiffers"))
    #expect(detail.contains("(owner=Artist trackCount=2 discCount=1 compilation=false tracks=3)"))
    #expect(detail.contains("(owner=Artist trackCount=3 discCount=1 compilation=false tracks=1)"))
    #expect(detail.contains("(owner=Artist trackCount=2 discCount=2 compilation=false tracks=1)"))
    #expect(detail.hasSuffix("outliers=3,4"))
  }

  @Test func compilationFlagDifferenceSplits() {
    let tracks = [track(id: 1), track(id: 2, albumArtist: "Artist", compilation: true)]
    let findings = tracks.albumSplitFindings
    #expect(findings.count == 1)
    #expect(findings[0].detail.contains("reasons=sameOwnerDiffers"))
    #expect(findings[0].detail.hasSuffix("outliers=2"))
  }

  @Test func tieBreakIsDeterministic() {
    let tracks = [track(id: 1), track(id: 2, trackCount: 3)]
    #expect(tracks.albumSplitFindings == tracks.reversed().albumSplitFindings)
    #expect(tracks.albumSplitFindings[0].detail.hasSuffix("outliers=2"))
  }

  @Test func sameNameDifferentArtistsIsNotSplit() {
    let tracks = [track(id: 1, artist: "A"), track(id: 2, artist: "B")]
    #expect(tracks.albumSplitFindings.isEmpty)
    #expect(Set(tracks.map(\.albumIdentity)).count == 2)
  }

  @Test func discsAreSeparateAlbumsWithoutSplit() {
    let tracks = [
      track(id: 1, discCount: 2, discNumber: 1), track(id: 2, discCount: 2, discNumber: 2),
    ]
    #expect(Set(tracks.map(\.albumIdentity)).count == 2)
    #expect(tracks.albumSplitFindings.isEmpty)
  }

  @Test func findingsAreOrdered() {
    let tracks = [
      track(id: 1, album: "B"), track(id: 2, album: "B", trackCount: 3),
      track(id: 3, album: "A"), track(id: 4, album: "A", trackCount: 3),
    ]
    #expect(
      tracks.albumSplitFindings.map { String($0.detail.prefix(7)) } == ["album=A", "album=B"])
  }

  @Test func songsOfOneAlbumWithTheSameNumberAndDifferentNamesAreLogged() {
    let tracks = [
      Track(album: "Album", artist: "A", name: "One", persistentID: 2, trackNumber: 3),
      Track(album: "Album", artist: "A", name: "Two", persistentID: 1, trackNumber: 3),
      Track(album: "Album", artist: "A", name: "Other", persistentID: 3, trackNumber: 4),
    ]
    let findings = tracks.duplicateTrackNumberFindings
    #expect(findings.count == 1)
    #expect(findings[0].code == .duplicateTrackNumber)
    #expect(findings[0].persistentID == nil)
    #expect(findings[0].related == [1, 2])
    #expect(
      findings[0].detail == "album=Album discNumber=1 trackNumber=3 songs=\"Two\" [1], \"One\" [2]")
  }

  @Test func sameNameIsTheSameTrackAndEachDiscHasItsOwnNumbers() {
    let sameName = [
      Track(album: "Album", artist: "A", name: "Song", persistentID: 1, trackNumber: 1),
      Track(album: "Album", artist: "A", name: "Song", persistentID: 2, trackNumber: 1),
    ]
    let discs = [
      Track(
        album: "Discs", artist: "A", discNumber: 1, name: "One", persistentID: 3, trackNumber: 1),
      Track(
        album: "Discs", artist: "A", discNumber: 2, name: "Two", persistentID: 4, trackNumber: 1),
    ]
    #expect((sameName + discs).duplicateTrackNumberFindings.isEmpty)
  }

  @Test func variousArtistsWithoutTheFlagIsLogged() {
    let tracks = [
      track(id: 1, artist: "A", albumArtist: "Various Artists"),
      track(id: 2, artist: "B", albumArtist: "Various Artists"),
    ]
    let findings = tracks.compilationFlagFindings
    #expect(findings.count == 1)
    #expect(findings[0].code == .compilationFlagMismatch)
    #expect(findings[0].persistentID == nil)
    #expect(findings[0].detail.contains("reason=variousArtistsNotCompilation"))
    #expect(findings[0].detail.hasSuffix("songArtists=2 tracks=2"))
  }

  @Test func flagWithOneArtistIsLoggedForEachDisc() {
    let tracks = [
      track(id: 1, artist: "Band", compilation: true, discNumber: 1),
      track(id: 2, artist: "Band", compilation: true, discNumber: 2),
    ]
    let details = tracks.compilationFlagFindings.map(\.detail)
    #expect(details.count == 2)
    #expect(details.allSatisfy { $0.contains("reason=compilationWithOneArtist") })
    #expect(details[0].contains("discNumber=1") && details[1].contains("discNumber=2"))
  }

  @Test func compilationOfSeveralArtistsAndPlainAlbumAreNotLogged() {
    let compilation = [
      track(id: 1, album: "Hits", artist: "A", compilation: true),
      track(id: 2, album: "Hits", artist: "B", compilation: true),
    ]
    let plain = [track(id: 3, album: "Solo", artist: "C")]
    #expect((compilation + plain).compilationFlagFindings.isEmpty)
  }
}

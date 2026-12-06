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
  private let none = SoleArtistCompilations()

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
    ).albumOwner(none)
    #expect(owner.name == SortableName(name: "Band", sorted: "Band, The"))
  }

  @Test func emptyAlbumArtistIsIgnored() {
    let owner = track(id: 1, albumArtist: "").albumOwner(none)
    #expect(owner.name.name == "Artist")
  }

  @Test func compilationFallback() {
    let owner = track(id: 1, compilation: true).albumOwner(none)
    #expect(owner.name.name == "Various Artists")
  }

  @Test func trackArtistOwns() {
    let owner = track(id: 1, artist: nil, albumArtist: nil).albumOwner(none)
    #expect(owner.name == SortableName())
    #expect(track(id: 2).albumOwner(none).name.name == "Artist")
  }

  @Test func variousArtistsAlbumArtistMatchesFallback() {
    let explicit = track(id: 1, albumArtist: "Various Artists", compilation: true)
    let fallback = track(id: 2, compilation: true)
    #expect(explicit.albumIdentity(none) == fallback.albumIdentity(none))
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
    #expect(Set(tracks.map { $0.albumIdentity(none) }).count == 2)
  }

  @Test func discsAreSeparateAlbumsWithoutSplit() {
    let tracks = [
      track(id: 1, discCount: 2, discNumber: 1), track(id: 2, discCount: 2, discNumber: 2),
    ]
    #expect(Set(tracks.map { $0.albumIdentity(none) }).count == 2)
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

  @Test func flagWithOneArtistIsNotLogged() {
    let tracks = [
      track(id: 1, artist: "Band", compilation: true, discNumber: 1),
      track(id: 2, artist: "Band", compilation: true, discNumber: 1),
    ]
    #expect(tracks.compilationFlagFindings.isEmpty)
  }

  /// Two tracks and a track count of two: the album is all there.
  private func flagged(
    _ artists: [String], album: String = "Hits", trackCount: Int? = nil, discNumber: Int = 1,
    albumArtist: String? = nil, firstID: UInt = 1
  ) -> [Track] {
    artists.enumerated().map { index, artist in
      track(
        id: firstID + UInt(index), album: album, artist: artist, albumArtist: albumArtist,
        compilation: true, trackCount: trackCount ?? artists.count, discNumber: discNumber)
    }
  }

  private func owners(_ tracks: [Track]) -> Set<String> {
    let sole = SoleArtistCompilations(tracks)
    return Set(tracks.map { $0.albumIdentity(sole).owner })
  }

  @Test func compilationOfOneArtistIsTheArtistsAlbum() {
    let tracks = flagged(["Band", "Band"])
    #expect(owners(tracks) == ["Band"])
    #expect(Set(AlbumIndex(tracks).albums.map(\.identity.owner)) == ["Band"])
    #expect(tracks.albumSplitFindings.isEmpty)
  }

  @Test func compilationOfSeveralArtistsIsVariousArtists() {
    #expect(owners(flagged(["A", "B"])) == [variousArtistsName])
  }

  @Test func compilationThatHasOnlySomeOfItsSongsStaysVariousArtists() {
    // One song of an album of ten: the artists of the other nine are not known.
    #expect(owners(flagged(["A"], trackCount: 10)) == [variousArtistsName])
    #expect(owners(flagged(["A", "A"], trackCount: 3)) == [variousArtistsName])
    #expect(owners(flagged(["A", "A", "A"], trackCount: 3)) == ["A"])
  }

  @Test func eachDiscOfACompilationIsDecidedOnItsOwn() {
    let tracks =
      flagged(["A", "A"], discNumber: 1) + flagged(["A", "B"], discNumber: 2, firstID: 10)
    let sole = SoleArtistCompilations(tracks)
    #expect(
      tracks.map { $0.albumIdentity(sole).owner } == [
        "A", "A", "Various Artists", "Various Artists",
      ])
  }

  @Test func theAlbumArtistAndTheFlagLessAlbumAreNotChanged() {
    #expect(owners(flagged(["A", "A"], albumArtist: "Group")) == ["Group"])
    let plain = [track(id: 1, artist: "A"), track(id: 2, artist: "A")]
    #expect(owners(plain) == ["A"])
  }

  @Test func soleArtistOwnerKeepsTheSortName() {
    let tracks = [
      Track(
        album: "Hits", artist: "Band", compilation: true, name: "One", persistentID: 1,
        sortArtist: "Band, The", trackCount: 1)
    ]
    #expect(
      tracks[0].albumOwner(SoleArtistCompilations(tracks)).name
        == SortableName(name: "Band", sorted: "Band, The"))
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

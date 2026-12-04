//
//  AlbumTitleVariantsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct AlbumTitleVariantsTests {
  private func track(
    id: UInt, album: String, artist: String = "Artist", discCount: Int = 1, discNumber: Int = 1
  ) -> Track {
    Track(
      album: album, artist: artist, discCount: discCount, discNumber: discNumber,
      name: "Song \(id)", persistentID: id, trackCount: 2)
  }

  /// The names that one owner has, one track each.
  private func tracks(_ names: [String], artist: String = "Artist") -> [Track] {
    names.enumerated().map { track(id: UInt($0.offset + 1), album: $0.element, artist: artist) }
  }

  @Test func aSuffixOfAnotherKindIsLogged() {
    for names in [
      ["The Whole Love", "The Whole Love (Bonus Disc)"],
      ["Fade", "Fade (Bonus)"],
      ["Grand Bargain!", "Grand Bargain! - Single"],
      ["Yoshimi Battles The Pink Robots", "Yoshimi Battles The Pink Robots (Bootleg)"],
      ["Very Best Of Buck Owens (Vol. 1)", "Very Best Of Buck Owens (Vol. 2)"],
      [
        "The Name Of This Band Is Talking Heads (1977-1979)",
        "The Name Of This Band Is Talking Heads (1980-1981)",
      ],
      ["Reflektor [Disc 1]", "Reflektor (Remastered)"],
    ] {
      let findings = tracks(names).albumTitleVariantFindings
      #expect(findings.count == 1, "\(names)")
      #expect(findings.first?.code == .albumTitleVariant)
      #expect(findings.first?.persistentID == nil)
    }
  }

  @Test func theDetailHasTheTitleTheOwnerAndEveryName() {
    let all = [
      track(id: 1, album: "All Things Must Pass", artist: "George Harrison", discCount: 2),
      track(
        id: 2, album: "All Things Must Pass", artist: "George Harrison", discCount: 2,
        discNumber: 2),
      track(
        id: 3, album: "All Things Must Pass (Bonus Material)", artist: "George Harrison",
        discCount: 2),
    ]
    #expect(
      all.albumTitleVariantFindings.map(\.detail) == [
        "title=All Things Must Pass owner=George Harrison names=\"All Things Must Pass\" (discNumbers=1,2 discCounts=2 tracks=2) \"All Things Must Pass (Bonus Material)\" (discNumbers=1 discCounts=2 tracks=1)"
      ])
  }

  @Test func suffixesAreTakenOffAsOftenAsThereAreSome() {
    #expect(
      tracks(["Live [Disc 1] [Bonus]", "Live (Alternate)"]).albumTitleVariantFindings.count == 1)
    #expect(
      tracks(["Luaka Bop - Zero Accidents (Slow Jams)", "Luaka Bop - Zero Accidents (Steamy Hits)"])
        .albumTitleVariantFindings.count == 1)
  }

  @Test func theCaseOfTheTitleDoesNotMatter() {
    #expect(tracks(["Fade", "fade (Bonus)"]).albumTitleVariantFindings.count == 1)
  }

  @Test func discsThatDifferOnlyByTheirMarkerAreLeftToTheDiscFinding() {
    let discs = tracks(["Reflektor [Disc 1]", "Reflektor [Disc 2]", "Reflektor (Disc 3)"])
    #expect(discs.albumTitleVariantFindings.isEmpty)
    #expect(discs.discNameFindings.count == 1)
  }

  @Test func albumsThatAreNotVariantsAreNotLogged() {
    // One name, even for several discs.
    #expect(
      [
        track(id: 1, album: "Beethoven: 9 Symphonies (Recordings from 1961-62)", discCount: 5),
        track(
          id: 2, album: "Beethoven: 9 Symphonies (Recordings from 1961-62)", discCount: 5,
          discNumber: 2),
      ].albumTitleVariantFindings.isEmpty)
    // A suffix on the only name.
    #expect(tracks(["Live (Disc Two)"]).albumTitleVariantFindings.isEmpty)
    // Different titles.
    #expect(tracks(["Fade", "Faded (Bonus)"]).albumTitleVariantFindings.isEmpty)
    // A name that is only a suffix is not emptied.
    #expect(tracks(["(Live)", "(Bonus)"]).albumTitleVariantFindings.isEmpty)
    // A dash with no spaces is part of the name.
    #expect(tracks(["Jay-Z", "Jay"]).albumTitleVariantFindings.isEmpty)
  }

  @Test func albumsOfDifferentOwnersAreNotVariants() {
    let both =
      tracks(["Taking Tiger Mountain (By Strategy)"], artist: "Brian Eno")
      + [
        track(
          id: 9, album: "Taking Tiger Mountain", artist: "Doug Hilsinger / Caroleen Beatty")
      ]
    #expect(both.albumTitleVariantFindings.isEmpty)
  }

  @Test func findingsAreInTheOrderOfOwnerAndTitle() {
    let all =
      tracks(["Z", "Z (Live)"], artist: "B") + tracks(["Y", "Y (Live)"], artist: "B")
      + tracks(["X", "X (Live)"], artist: "A")
    #expect(
      all.albumTitleVariantFindings.map {
        $0.detail.split(separator: " ").prefix(2).joined(separator: " ")
      }
        == ["title=X owner=A", "title=Y owner=B", "title=Z owner=B"])
  }
}

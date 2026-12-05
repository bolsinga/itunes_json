//
//  AlbumIndexTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation
import Testing

@testable import iTunesArchive

/// The album findings, worked out from an `AlbumIndex`, on libraries that have every kind of album
/// that they look for. What each finding says is tested one by one in `AlbumOwnerTests`,
/// `DiscNamesTests` and `AlbumTitleVariantsTests`. These are what has to be true of all of them
/// together.
struct AlbumIndexTests {
  /// A sequence that is always the same, so a failure can be run again.
  private struct Sequence {
    var state: UInt64
    mutating func next(_ bound: Int) -> Int {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Int((state >> 33) % UInt64(bound))
    }
  }

  /// A library with every kind of thing the findings look for, in a random order. There are few
  /// artists and a few names, so albums of different artists share a name, and albums of one
  /// artist share a title but for a suffix.
  private func library(seed: UInt64, albums: Int) -> [Track] {
    var random = Sequence(state: seed)
    let artists = ["A", "B", "C", "The D", "Ünïcode E", "Various Artists"]
    let titles = ["Live", "Fade", "Hits", "Substance", "Embryonic", "Café", "x"]
    let suffixes = [
      "", "", "", " [Disc 1]", " [Disc 2]", " (CD 2)", " (Disc One)", " - Disc Two", " (Deluxe)",
      " (Bonus Disc)", " - Single", " (live)", " [Live] [Disc 1]",
    ]
    var tracks = [Track]()
    var id: UInt = 100
    for _ in 0..<albums {
      let artist = artists[random.next(artists.count)]
      var title = titles[random.next(titles.count)] + suffixes[random.next(suffixes.count)]
      if random.next(8) == 0 { title = title.lowercased() }
      let albumName: String? = random.next(40) == 0 ? nil : (random.next(60) == 0 ? "" : title)
      let flag: Bool? = [nil, nil, false, true][random.next(4)]
      let albumArtist: String? = [nil, nil, "Various Artists", artist, ""][random.next(5)]
      let discs = 1 + random.next(3)
      let trackCount = 3 + random.next(6)
      for disc in 1...discs {
        for number in 1...(2 + random.next(7)) {
          id += UInt(1 + random.next(4))
          // Tracks of an album that disagree about it, so that it splits.
          let count = random.next(15) == 0 ? trackCount + 1 : trackCount
          let discCount = random.next(25) == 0 ? discs + 1 : discs
          let onFlag = random.next(30) == 0 ? !(flag ?? false) : flag
          // The same number twice, with names that are the same, and with names that are not.
          let numbered = random.next(12) == 0 ? max(1, number - 1) : number
          let trackArtist =
            flag == true && random.next(3) != 0 ? artists[random.next(artists.count)] : artist
          let name = random.next(10) == 0 ? "Same name" : "Song \(id)"
          tracks.append(
            Track(
              album: albumName, albumArtist: albumArtist, artist: trackArtist, compilation: onFlag,
              discCount: discCount, discNumber: random.next(40) == 0 ? nil : disc, name: name,
              persistentID: id, trackCount: count,
              trackNumber: random.next(50) == 0 ? nil : numbered
            ))
        }
      }
    }
    for index in tracks.indices.reversed() where index > 0 {
      tracks.swapAt(index, random.next(index + 1))
    }
    return tracks
  }

  /// The tracks in another order, which is always the same for a seed.
  private func reordered(_ tracks: [Track], seed: UInt64) -> [Track] {
    var random = Sequence(state: seed)
    var result = tracks
    for index in result.indices.reversed() where index > 0 {
      result.swapAt(index, random.next(index + 1))
    }
    return result
  }

  @Test func theFindingsDoNotDependOnTheOrderOfTheTracks() {
    var codes = [AlbumFindingCode: Int]()
    for seed in 1...30 {
      let tracks = library(seed: UInt64(seed), albums: 20 + seed * 2)
      let findings = tracks.albumFindings
      for finding in findings { codes[finding.code, default: 0] += 1 }
      #expect(tracks.reversed().albumFindings == findings, "reversed \(seed)")
      for other in 1...3 {
        let shuffled = reordered(tracks, seed: UInt64(seed * 10 + other))
        #expect(shuffled.albumFindings == findings, "shuffled \(seed) \(other)")
      }
    }
    // So that they are not the same for having nothing in them.
    for code in [
      AlbumFindingCode.albumSplit, .duplicateTrackNumber, .compilationFlagMismatch,
      .discNameMismatch, .albumTitleVariant,
    ] {
      #expect((codes[code] ?? 0) >= 20, "\(code): \(codes[code] ?? 0)")
    }
  }

  @Test func theFindingsWorkedOutAtTheSameTimeAreTheSameAndInTheSameOrder() async {
    for seed in 1...20 {
      let tracks = library(seed: UInt64(seed) * 1000, albums: 30 + seed * 4)
      let together = await AlbumIndex.albumFindings(of: tracks)
      #expect(together == tracks.albumFindings, "seed \(seed)")
      // In the order they are written.
      #expect(
        together
          == tracks.albumSplitFindings + tracks.duplicateTrackNumberFindings
          + tracks.compilationFlagFindings + tracks.discNameFindings
          + tracks.albumTitleVariantFindings, "seed \(seed)")
    }
  }

  @Test func noTracksAndOneTrackHaveNoFindings() {
    #expect([Track]().albumFindings.isEmpty)
    #expect([Track(album: "A", artist: "B", name: "C", persistentID: 1)].albumFindings.isEmpty)
  }
}

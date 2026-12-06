//
//  AlbumIndex.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// The albums of the tracks of a snapshot, worked out once. There are many more tracks than album
/// rows (an album is `AlbumIdentity`), and every album finding is a question about the albums, so
/// each of them used to group all the tracks again, and work out the identity of each track again.
/// Now the tracks are grouped once, and the findings read the albums, and go back to the tracks of
/// the few albums that have a finding.
package struct AlbumIndex: Sendable {
  package struct Album: Sendable {
    package let identity: AlbumIdentity
    /// Where the tracks of the album are in `tracks`, as indices into it, in the order they are
    /// there. They are not the numbers of the tracks on the album. The tracks of a snapshot are in
    /// the order of their persistent IDs, so the tracks of an album are spread out: an album of
    /// three tracks can have `trackIndices` of `[4, 1207, 9981]`. An index is kept and not the
    /// track, because a track has dozens of strings, and copying them is what this index avoids.
    package var trackIndices: [Int]
  }

  package let tracks: [Track]
  /// The albums, in the order their first track is in `tracks`.
  package let albums: [Album]

  /// What was worked out of the names of albums, which is the same for any snapshot.
  package let names: AlbumNameCache

  /// - Parameter names: Where the names of the albums of the snapshots before are kept. A caller
  ///   that has many snapshots gives the same one to each.
  package init(_ tracks: [Track], names: AlbumNameCache = AlbumNameCache()) {
    let soleArtists = SoleArtistCompilations(tracks)
    var found = [AlbumIdentity: Int]()
    var albums = [Album]()
    for (trackIndex, track) in tracks.enumerated() {
      let identity = track.albumIdentity(soleArtists)
      if let index = found[identity] {
        albums[index].trackIndices.append(trackIndex)
      } else {
        found[identity] = albums.count
        albums.append(Album(identity: identity, trackIndices: [trackIndex]))
      }
    }
    self.tracks = tracks
    self.albums = albums
    self.names = names
  }

  /// Every album finding, in the order they are written: the album split, the duplicate track
  /// numbers, the compilation flag, the disc names and the title variants.
  package var albumFindings: [AlbumFinding] {
    albumSplitFindings + duplicateTrackNumberFindings + compilationFlagFindings
      + discNameFindings + albumTitleVariantFindings
  }

  /// The same findings in the same order, with the two that read the name of every album (the
  /// disc names and the title variants, which are the longest) worked out at the same time as
  /// each other and as the other three.
  package static func albumFindings(of tracks: [Track], names: AlbumNameCache = AlbumNameCache())
    async -> [AlbumFinding]
  {
    let index = AlbumIndex(tracks, names: names)
    async let discs = index.discNameFindings
    async let variants = index.albumTitleVariantFindings
    let others =
      index.albumSplitFindings + index.duplicateTrackNumberFindings
      + index.compilationFlagFindings
    return await others + discs + variants
  }
}

/// What the tracks of one album name have, for the findings that compare names.
struct AlbumNameStats {
  var discNumbers = Set<Int>()
  var discCounts = Set<Int>()
  var tracks = 0
}

extension AlbumIndex {
  /// The albums by their name, with the disc numbers and disc counts their tracks have and how
  /// many tracks. Albums that have the same name but are other rows (a track count, a compilation
  /// flag) are added.
  func nameStats(of albumIndices: [Int]) -> [String: AlbumNameStats] {
    var byName = [String: AlbumNameStats]()
    for index in albumIndices {
      let album = albums[index]
      byName[album.identity.name, default: AlbumNameStats()].add(album)
    }
    return byName
  }
}

extension AlbumNameStats {
  fileprivate mutating func add(_ album: AlbumIndex.Album) {
    discNumbers.insert(album.identity.discNumber)
    discCounts.insert(album.identity.discCount)
    tracks += album.trackIndices.count
  }
}

extension Dictionary where Key == String, Value == AlbumNameStats {
  /// Each album name with the disc numbers and disc counts its tracks have and how many tracks.
  var namesDetail: String {
    keys.sorted().map { name in
      let stats = self[name] ?? AlbumNameStats()
      let numbers = stats.discNumbers.sorted().map(String.init)
      let counts = stats.discCounts.sorted().map(String.init)
      return
        "\"\(name)\" (discNumbers=\(numbers.joined(separator: ",")) discCounts=\(counts.joined(separator: ",")) tracks=\(stats.tracks))"
    }.joined(separator: " ")
  }
}

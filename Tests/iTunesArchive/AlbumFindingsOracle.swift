//
//  AlbumFindingsOracle.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

@testable import iTunesArchive

// The five album findings as they were before they were worked out from an `AlbumIndex`, kept
// for the tests to compare the new ones with. They are copies, with other names, and they are not
// to be changed: the point is that they are not the code that is tested.

private struct OracleAlbumGroupKey: Hashable {
  let name: String
  let discNumber: Int
}

extension AlbumIdentity {
  fileprivate var oracleSortKey: [String] {
    [owner, String(trackCount), String(discCount), String(compilation)]
  }
}

extension Array where Element == Track {
  /// One finding for each album name and disc number that would become more than one album row
  /// for a reason in `AlbumSplitReason`.
  var oracleAlbumSplitFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self) {
      OracleAlbumGroupKey(name: $0.album ?? "", discNumber: $0.albumDiscNumber)
    }
    return groups.keys.sorted { ($0.name, $0.discNumber) < ($1.name, $1.discNumber) }
      .compactMap { key in
        let tracks = groups[key] ?? []
        let counts = tracks.reduce(into: [AlbumIdentity: Int]()) {
          $0[$1.albumIdentity, default: 0] += 1
        }
        guard counts.count > 1 else { return nil }

        var reasons = Set<AlbumSplitReason>()
        let byOwner = Dictionary(grouping: counts.keys, by: \.owner)
        if byOwner.values.contains(where: { $0.count > 1 }) { reasons.insert(.sameOwnerDiffers) }
        if byOwner.count > 1 && counts.keys.contains(where: \.compilation) {
          reasons.insert(.compilationOwnersDiffer)
        }
        guard !reasons.isEmpty else { return nil }

        let variants = counts.sorted { lhs, rhs in
          if lhs.value != rhs.value { return lhs.value > rhs.value }
          return lhs.key.oracleSortKey.lexicographicallyPrecedes(rhs.key.oracleSortKey)
        }
        let common = variants[0].key
        let outliers = tracks.filter { $0.albumIdentity != common }.map(\.persistentID).sorted()
        let variantText = variants.map {
          "(owner=\($0.key.owner) trackCount=\($0.key.trackCount) discCount=\($0.key.discCount) compilation=\($0.key.compilation) tracks=\($0.value))"
        }.joined(separator: " ")
        let reasonText = reasons.sorted().map(\.rawValue).joined(separator: ",")
        let outlierText = outliers.map(String.init).joined(separator: ",")
        return AlbumFinding(
          persistentID: nil, code: .albumSplit,
          detail:
            "album=\(key.name) discNumber=\(key.discNumber) reasons=\(reasonText) variants=\(variantText) outliers=\(outlierText)",
          related: outliers
        )
      }
  }
}

private struct OracleNumberedAlbumKey: Hashable {
  let album: AlbumIdentity
  let trackNumber: Int
}

extension Array where Element == Track {
  /// One finding for each album row and track number that has songs with different names. One of
  /// them has the wrong number, which Music has to fix. Songs with the same name are the same
  /// track under more than one persistent ID, which is not this problem (see RFC 0005, "A track
  /// that is more than one song").
  var oracleDuplicateTrackNumberFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self) {
      OracleNumberedAlbumKey(album: $0.albumIdentity, trackNumber: $0.trackNumber ?? 0)
    }
    return groups.keys.sorted {
      (
        $0.album.owner, $0.album.name, $0.album.discNumber, $0.album.trackCount,
        $0.album.discCount * 2 + ($0.album.compilation ? 1 : 0), $0.trackNumber
      )
        < (
          $1.album.owner, $1.album.name, $1.album.discNumber, $1.album.trackCount,
          $1.album.discCount * 2 + ($1.album.compilation ? 1 : 0), $1.trackNumber
        )
    }
    .compactMap { key in
      let tracks = (groups[key] ?? []).sorted { $0.persistentID < $1.persistentID }
      guard Set(tracks.map(\.name)).count > 1 else { return nil }
      let songs = tracks.map { "\"\($0.name)\" [\($0.persistentID)]" }.joined(separator: ", ")
      return AlbumFinding(
        persistentID: nil, code: .duplicateTrackNumber,
        detail:
          "album=\(key.album.name) discNumber=\(key.album.discNumber) trackNumber=\(key.trackNumber) songs=\(songs)",
        related: tracks.map(\.persistentID))
    }
  }
}

extension Array where Element == Track {
  /// One finding for each album row whose compilation flag and owner disagree. It is a compilation
  /// that Music does not flag when `Various Artists` owns the album and it has no flag. It is a
  /// flag with one artist on the album when it has the flag and all its songs have one artist.
  ///
  /// Like `albumSplit`, it only logs: whether the flag or the owner is wrong is for Music to fix.
  var oracleCompilationFlagFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self, by: \.albumIdentity)
    return groups.keys.sorted {
      ($0.owner, $0.name, $0.discNumber, $0.trackCount, $0.discCount, $0.compilation ? 1 : 0)
        < ($1.owner, $1.name, $1.discNumber, $1.trackCount, $1.discCount, $1.compilation ? 1 : 0)
    }
    .compactMap { identity in
      let tracks = groups[identity] ?? []
      let artists = Set(tracks.map { $0.artistName?.name ?? "" })
      let reason: String
      if identity.owner == variousArtistsName && !identity.compilation {
        reason = "variousArtistsNotCompilation"
      } else if identity.compilation && artists.count == 1 {
        reason = "compilationWithOneArtist"
      } else {
        return nil
      }
      return AlbumFinding(
        persistentID: nil, code: .compilationFlagMismatch,
        detail:
          "album=\(identity.name) discNumber=\(identity.discNumber) owner=\(identity.owner) compilation=\(identity.compilation) reason=\(reason) songArtists=\(artists.count) tracks=\(tracks.count)"
      )
    }
  }
}

extension Dictionary where Key == String, Value == [Track] {
  /// Each album name with the disc numbers and disc counts its tracks have and how many tracks.
  var oracleNamesDetail: String {
    keys.sorted().map { name in
      let named = self[name] ?? []
      let numbers = Set(named.map(\.albumDiscNumber)).sorted().map(String.init)
      let counts = Set(named.map(\.albumDiscCount)).sorted().map(String.init)
      return
        "\"\(name)\" (discNumbers=\(numbers.joined(separator: ",")) discCounts=\(counts.joined(separator: ",")) tracks=\(named.count))"
    }.joined(separator: " ")
  }
}

private struct OracleDiscNameKey: Hashable {
  let owner: String
  let name: String
}

extension Array where Element == Track {
  /// One finding for each album of one owner that has more than one name, because the name of a
  /// disc ends in its disc number, as in "The Beatles (White Album) [Disc 1]" and "[Disc 2]". Each
  /// disc becomes its own album already (the disc number is in the identity), so the name does not
  /// have to say it, and the discs have names that Music does not group. A name that is the same
  /// for every disc is not a finding.
  ///
  /// Like `albumSplit`, it only logs: the names are for Music to fix.
  var oracleDiscNameFindings: [AlbumFinding] {
    var suffixes = AlbumNameSuffixes()
    let groups = Dictionary(grouping: self) { track in
      OracleDiscNameKey(
        owner: track.albumIdentity.owner,
        name: suffixes.withoutDiscMarker(track.album ?? "").name)
    }
    return groups.keys.filter { !$0.name.isEmpty }.sorted {
      ($0.owner, $0.name) < ($1.owner, $1.name)
    }
    .compactMap { key in
      let tracks = groups[key] ?? []
      let byName = Dictionary(grouping: tracks) { $0.album ?? "" }
      guard byName.count > 1,
        byName.keys.contains(where: { suffixes.withoutDiscMarker($0).hadMarker })
      else { return nil }
      return AlbumFinding(
        persistentID: nil, code: .discNameMismatch,
        detail: "album=\(key.name) owner=\(key.owner) names=\(byName.oracleNamesDetail)")
    }
  }
}

private struct OracleTitleKey: Hashable {
  let owner: String
  /// The title in lowercase, so "Fade" and "fade (Bonus)" are the same title.
  let title: String
}

extension Array where Element == Track {
  /// One finding for each album of one owner that has more than one name with the same title once
  /// the suffixes are taken off, such as "Fade" and "Fade (Bonus)", "Embryonic" and "Embryonic
  /// (Alternate)", or "Substance [Disc 1]" and "Substance (Remastered)". These are albums that
  /// Music does not group, which is what a suffix of a bonus disc, an edition or a volume does.
  /// Some are meant, such as a remaster next to the original, and some are a disc that has a name
  /// of its own, which is the point of the finding.
  ///
  /// An album that `discNameFindings` already has, because only the disc markers differ, is not
  /// found again. Like `albumSplit`, it only logs: the names are for Music to fix.
  var oracleAlbumTitleVariantFindings: [AlbumFinding] {
    var suffixes = AlbumNameSuffixes()
    let groups = Dictionary(grouping: self) { track in
      OracleTitleKey(
        owner: track.albumIdentity.owner,
        title: suffixes.withoutSuffixes(track.album ?? "").lowercased())
    }
    return groups.keys.filter { !$0.title.isEmpty }.sorted {
      ($0.owner, $0.title) < ($1.owner, $1.title)
    }
    .compactMap { key in
      let byName = Dictionary(grouping: groups[key] ?? []) { $0.album ?? "" }
      guard byName.count > 1 else { return nil }
      // Only the disc markers differ: that is `discNameMismatch`.
      let withoutMarkers = Set(byName.keys.map { suffixes.withoutDiscMarker($0).name })
      guard withoutMarkers.count > 1 else { return nil }
      let title = byName.keys.sorted().first.map { suffixes.withoutSuffixes($0) } ?? key.title
      return AlbumFinding(
        persistentID: nil, code: .albumTitleVariant,
        detail: "title=\(title) owner=\(key.owner) names=\(byName.oracleNamesDetail)")
    }
  }
}

extension Array where Element == Track {
  /// The five, in the order they are written.
  var oracleAlbumFindings: [AlbumFinding] {
    oracleAlbumSplitFindings + oracleDuplicateTrackNumberFindings + oracleCompilationFlagFindings
      + oracleDiscNameFindings + oracleAlbumTitleVariantFindings
  }
}

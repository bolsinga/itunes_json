//
//  DiscNames.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation
import Synchronization

/// What was worked out of album names, for the snapshots that come after. The albums of a library
/// hardly change from one snapshot to the next, so the names that the findings read are nearly
/// all names that an earlier snapshot had, and the regular expressions that take the suffixes off
/// them are the longest part of a finding. A name is worked out once for the whole history.
///
/// Snapshots are worked out at the same time as each other, so what is kept is behind a lock. It
/// only holds what is worked out from a name alone, so a name gives the same whichever snapshot
/// worked it out.
package final class AlbumNameCache: Sendable {
  /// A name is the key by its bytes. `String` is equal to another that has the same characters
  /// in other bytes ("é" and "e" with an accent), and what is kept for a name is made of the
  /// bytes of the name, so a name has to get what its own bytes give, and not what the first name
  /// that is equal to it gave, which depends on which snapshot was worked out first.
  private struct ExactName: Hashable {
    let name: String

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.name.utf8.elementsEqual(rhs.name.utf8) }

    func hash(into hasher: inout Hasher) {
      var name = name
      name.withUTF8 { hasher.combine(bytes: UnsafeRawBufferPointer($0)) }
    }
  }

  private struct Names {
    var withoutDiscMarkers = [ExactName: DiscMarkerResult]()
    var withoutSuffixes = [ExactName: String]()
  }

  private let names = Mutex(Names())

  package init() {}

  fileprivate func withoutDiscMarker(_ name: String) -> DiscMarkerResult? {
    names.withLock { $0.withoutDiscMarkers[ExactName(name: name)] }
  }

  fileprivate func keep(_ result: DiscMarkerResult, forDiscMarkerOf name: String) {
    names.withLock { $0.withoutDiscMarkers[ExactName(name: name)] = result }
  }

  fileprivate func withoutSuffixes(_ name: String) -> String? {
    names.withLock { $0.withoutSuffixes[ExactName(name: name)] }
  }

  fileprivate func keep(_ title: String, forSuffixesOf name: String) {
    names.withLock { $0.withoutSuffixes[ExactName(name: name)] = title }
  }
}

private typealias DiscMarkerResult = (name: String, hadMarker: Bool)

/// Takes the disc marker and the suffixes off album names. A regex is not `Sendable` and costs a
/// lot to make, so a finding makes one of these when it runs and not for each track, and each
/// regex is only made when a name is not in the cache, which has the names of the snapshots
/// before.
package struct AlbumNameSuffixes {
  /// A disc marker at the end of a name: "[Disc 1]", "(CD 2)", "(Disc 1 of 2)", "- Disc 2" or
  /// ": Disc Two". A disc number is digits or a number as a word.
  private lazy var discMarker: Regex<Substring> =
    /\s*(?:[\[(]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?\s*[\])]|[-–—:,]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?)\s*$/
    .ignoresCase()
  /// A suffix at the end of a name: "(...)", "[...]" or " - ...".
  private lazy var suffix: Regex<Substring> =
    /\s*(?:\([^()]*\)|\[[^\[\]]*\]|\s[-–—]\s[^-–—]*)$/
  private let cache: AlbumNameCache

  package init(cache: AlbumNameCache = AlbumNameCache()) {
    self.cache = cache
  }

  /// The name without a disc marker at its end, and whether it had one.
  package mutating func withoutDiscMarker(_ name: String) -> (name: String, hadMarker: Bool) {
    if let found = cache.withoutDiscMarker(name) { return found }
    var result = (name: name, hadMarker: false)
    if let match = name.firstMatch(of: discMarker) {
      result = (String(name[..<match.range.lowerBound]), true)
    }
    cache.keep(result, forDiscMarkerOf: name)
    return result
  }

  /// The title without the suffixes at its end. A suffix is taken off again until there is none,
  /// so "Live [Disc 1] [Bonus]" is "Live". A name that is only a suffix is left as it is.
  package mutating func withoutSuffixes(_ name: String) -> String {
    if let found = cache.withoutSuffixes(name) { return found }
    var title = name
    while let match = title.firstMatch(of: suffix), match.range.lowerBound > title.startIndex {
      title = String(title[..<match.range.lowerBound])
    }
    cache.keep(title, forSuffixesOf: name)
    return title
  }
}

private struct DiscNameKey: Hashable {
  let owner: String
  let name: String
}

extension AlbumIndex {
  /// One finding for each album of one owner that has more than one name, because the name of a
  /// disc ends in its disc number, as in "The Beatles (White Album) [Disc 1]" and "[Disc 2]". Each
  /// disc becomes its own album already (the disc number is in the identity), so the name does not
  /// have to say it, and the discs have names that Music does not group. A name that is the same
  /// for every disc is not a finding.
  ///
  /// Like `albumSplit`, it only logs: the names are for Music to fix.
  package var discNameFindings: [AlbumFinding] {
    var suffixes = AlbumNameSuffixes(cache: names)
    var groups = [DiscNameKey: [Int]]()
    for (index, album) in albums.enumerated() {
      let key = DiscNameKey(
        owner: album.identity.owner, name: suffixes.withoutDiscMarker(album.identity.name).name)
      groups[key, default: []].append(index)
    }
    return groups.keys.filter { !$0.name.isEmpty }.sorted {
      ($0.owner, $0.name) < ($1.owner, $1.name)
    }
    .compactMap { key in
      let byName = nameStats(of: groups[key] ?? [])
      guard byName.count > 1,
        byName.keys.contains(where: { suffixes.withoutDiscMarker($0).hadMarker })
      else { return nil }
      return AlbumFinding(
        persistentID: nil, code: .discNameMismatch,
        detail: "album=\(key.name) owner=\(key.owner) names=\(byName.namesDetail)")
    }
  }
}

extension Array where Element == Track {
  /// One finding for each album of one owner that has more than one name, because the name of a
  /// disc ends in its disc number, as in "The Beatles (White Album) [Disc 1]" and "[Disc 2]". Each
  /// disc becomes its own album already (the disc number is in the identity), so the name does not
  /// have to say it, and the discs have names that Music does not group. A name that is the same
  /// for every disc is not a finding.
  ///
  /// Like `albumSplit`, it only logs: the names are for Music to fix.
  package var discNameFindings: [AlbumFinding] { AlbumIndex(self).discNameFindings }
}

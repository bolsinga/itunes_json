//
//  DiscNames.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation

/// Takes the disc marker and the suffixes off album names. A regex is not `Sendable` and costs a
/// lot to make, so a finding makes one of these when it runs and not for each track, and each
/// name is worked out once, since many tracks have the same album.
package struct AlbumNameSuffixes {
  /// A disc marker at the end of a name: "[Disc 1]", "(CD 2)", "(Disc 1 of 2)", "- Disc 2" or
  /// ": Disc Two". A disc number is digits or a number as a word.
  private let discMarker: Regex<Substring> =
    /\s*(?:[\[(]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?\s*[\])]|[-–—:,]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?)\s*$/
    .ignoresCase()
  /// A suffix at the end of a name: "(...)", "[...]" or " - ...".
  private let suffix: Regex<Substring> =
    /\s*(?:\([^()]*\)|\[[^\[\]]*\]|\s[-–—]\s[^-–—]*)$/
  private var withoutDiscMarkers: [String: (name: String, hadMarker: Bool)] = [:]
  private var withoutSuffixes: [String: String] = [:]

  package init() {}

  /// The name without a disc marker at its end, and whether it had one.
  package mutating func withoutDiscMarker(_ name: String) -> (name: String, hadMarker: Bool) {
    if let found = withoutDiscMarkers[name] { return found }
    var result = (name: name, hadMarker: false)
    if let match = name.firstMatch(of: discMarker) {
      result = (String(name[..<match.range.lowerBound]), true)
    }
    withoutDiscMarkers[name] = result
    return result
  }

  /// The title without the suffixes at its end. A suffix is taken off again until there is none,
  /// so "Live [Disc 1] [Bonus]" is "Live". A name that is only a suffix is left as it is.
  package mutating func withoutSuffixes(_ name: String) -> String {
    if let found = withoutSuffixes[name] { return found }
    var title = name
    while let match = title.firstMatch(of: suffix), match.range.lowerBound > title.startIndex {
      title = String(title[..<match.range.lowerBound])
    }
    withoutSuffixes[name] = title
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
    var suffixes = AlbumNameSuffixes()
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

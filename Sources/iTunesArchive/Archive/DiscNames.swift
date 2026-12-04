//
//  DiscNames.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/3/26.
//

import Foundation

extension String {
  /// The name without a disc marker at its end, and whether it had one. A marker is "[Disc 1]",
  /// "(CD 2)", "(Disc 1 of 2)", "- Disc 2" or ": Disc Two". A disc number is digits or a number as a
  /// word. A regex is not `Sendable`, so it is made where it is used.
  package var withoutDiscMarker: (name: String, hadMarker: Bool) {
    let marker =
      /\s*(?:[\[(]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?\s*[\])]|[-–—:,]\s*(?:disc|disk|cd)\s*(?:\d+|one|two|three|four|five|six)(?:\s*(?:of|\/)\s*\d+)?)\s*$/
      .ignoresCase()
    guard let match = firstMatch(of: marker) else { return (self, false) }
    return (String(self[..<match.range.lowerBound]), true)
  }
}

extension Dictionary where Key == String, Value == [Track] {
  /// Each album name with the disc numbers and disc counts its tracks have and how many tracks.
  package var namesDetail: String {
    keys.sorted().map { name in
      let named = self[name] ?? []
      let numbers = Set(named.map(\.albumDiscNumber)).sorted().map(String.init)
      let counts = Set(named.map(\.albumDiscCount)).sorted().map(String.init)
      return
        "\"\(name)\" (discNumbers=\(numbers.joined(separator: ",")) discCounts=\(counts.joined(separator: ",")) tracks=\(named.count))"
    }.joined(separator: " ")
  }
}

private struct DiscNameKey: Hashable {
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
  package var discNameFindings: [AlbumFinding] {
    let groups = Dictionary(grouping: self) { track in
      DiscNameKey(
        owner: track.albumIdentity.owner, name: (track.album ?? "").withoutDiscMarker.name)
    }
    return groups.keys.filter { !$0.name.isEmpty }.sorted {
      ($0.owner, $0.name) < ($1.owner, $1.name)
    }
    .compactMap { key in
      let tracks = groups[key] ?? []
      let byName = Dictionary(grouping: tracks) { $0.album ?? "" }
      guard byName.count > 1, byName.keys.contains(where: { $0.withoutDiscMarker.hadMarker })
      else { return nil }
      return AlbumFinding(
        persistentID: nil, code: .discNameMismatch,
        detail: "album=\(key.name) owner=\(key.owner) names=\(byName.namesDetail)")
    }
  }
}

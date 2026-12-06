//
//  ArchiveReport.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/28/26.
//

import Foundation

/// What is wrong in the newest snapshot, as RFC 0005 finds it: the data to fix in Music. It is made
/// from the snapshot alone. The `findings` table of an archive is a history, because a finding is
/// written when it is first seen and is kept after the data is fixed, so it cannot say what is wrong
/// now.
package struct ArchiveReport: Sendable {
  package struct Section: Sendable {
    package let title: String
    package let lines: [String]
  }

  package let tag: String
  /// The music tracks of the snapshot, which are the ones that are archived.
  package let trackCount: Int
  package let sections: [Section]

  package init(tag: String, tracks: [Track]) {
    let music = tracks.filter(\.isMusic)
    let reduction = CatalogReduction(Tag(tag: tag, item: music))
    let names = Dictionary(
      reduction.entries.map { ($0.persistentID, $0) }, uniquingKeysWith: { first, _ in first })

    var sections = [Section]()

    // Tracks that lack a required number, by album. Several artists on one album are one line.
    let invalid = Dictionary(grouping: reduction.invalid) {
      "\($0.album) (no \($0.missing.joined(separator: ", ")))"
    }
    var invalidLines = [String: Int]()
    for (key, tracks) in invalid {
      let artists = Set(tracks.map(\.artist))
      let artist = artists.count == 1 ? artists.first ?? "" : "\(artists.count) artists"
      invalidLines["\(artist) — \(key)"] = tracks.count
    }
    sections.append(
      Section(
        title: "Tracks with no year, track count, track number or duration",
        lines: Self.countLines(invalidLines, total: reduction.invalid.count)))

    sections.append(
      Section(
        title: "Persistent IDs that two library entries have",
        lines: reduction.findings.filter { $0.code == .duplicatePersistentID }.map {
          "\($0.persistentID.map(String.init) ?? ""): \($0.detail)"
        }))

    // Albums that would be several albums. A track that is not valid has no track count to compare.
    sections.append(
      Section(
        title: "Albums that split into several albums",
        lines: reduction.tracks.albumSplitFindings.flatMap { finding in
          [finding.detail]
            + finding.related.compactMap { id in
              names[id].map {
                "  \"\($0.name)\" by \($0.artistName?.name ?? "") [\(id)]"
              }
            }
        }))

    // Songs of one album that have the same track number.
    sections.append(
      Section(
        title: "Songs of one album that have the same track number",
        lines: reduction.tracks.duplicateTrackNumberFindings.map(\.detail)))
    // A compilation that is not flagged, or a flag on an album that has one artist.
    sections.append(
      Section(
        title: "Albums whose compilation flag and owner disagree",
        lines: reduction.tracks.compilationFlagFindings.map(\.detail)))

    // An album artist that is not the artist of the songs of its album: the album is owned by
    // someone, and the songs are by someone else, or by more than one.
    sections.append(
      Section(
        title: "Albums whose album artist is not the artist of their songs",
        lines: reduction.tracks.albumArtistDifferences.map(\.detail)))

    // Discs of one album that have a disc number in their name.
    sections.append(
      Section(
        title: "Discs of one album that have different names",
        lines: reduction.tracks.discNameFindings.map(\.detail)))

    // Albums of one owner that have the same title but for a suffix.
    sections.append(
      Section(
        title: "Albums that have the same title but for a suffix",
        lines: reduction.tracks.albumTitleVariantFindings.map(\.detail)))

    // The same track in the library more than once, under different persistent IDs. Each entry has
    // its own play count, so the plays of one track are split, or counted twice.
    let byTrack = Dictionary(grouping: reduction.entries) {
      TrackKey(
        artist: $0.artistName?.name ?? "", album: $0.album ?? "", name: $0.name,
        trackNumber: $0.trackNumber ?? 0)
    }.filter { $0.value.count > 1 }
    sections.append(
      Section(
        title: "Tracks that are in the library more than once",
        lines: byTrack.isEmpty
          ? []
          : ["\(byTrack.count) track(s)"]
            + byTrack.sorted { $0.key < $1.key }.flatMap { key, entries in
              ["\(key.artist) — \(key.album) — \(key.name) (track \(key.trackNumber))"]
                + entries.sorted { $0.persistentID < $1.persistentID }.map {
                  "  \($0.persistentID): \($0.playCount ?? 0) plays, added \($0.dateAdded ?? "never"), \($0.size.map { "\($0) bytes" } ?? "no size")"
                }
            }))

    // Sort names, for every track including the ones that are not valid.
    var sortFindings = [CatalogFinding]()
    _ = CatalogReduction.fillSortNames(reduction.entries, findings: &sortFindings)
    sections.append(
      Section(
        title: "Artists with a sort name on only some tracks",
        lines: sortFindings.sorted { $0.detail < $1.detail }.map {
          "\($0.code.rawValue): \($0.detail)"
        }))

    self.tag = tag
    self.trackCount = music.count
    self.sections = sections
  }

  /// What makes two entries the same track. Swift compares strings by canonical equivalence, so the
  /// accents stored decomposed or precomposed are the same name here.
  private struct TrackKey: Hashable, Comparable {
    let artist: String
    let album: String
    let name: String
    let trackNumber: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
      (lhs.artist, lhs.album, lhs.name, lhs.trackNumber)
        < (rhs.artist, rhs.album, rhs.name, rhs.trackNumber)
    }
  }

  /// One line for each group, the biggest first, and the total as the first line.
  private static func countLines(_ counts: [String: Int], total: Int) -> [String] {
    guard total > 0 else { return [] }
    return ["\(total) track(s) in \(counts.count) group(s)"]
      + counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map {
        "\($0.value)  \($0.key)"
      }
  }

  package var text: String {
    var lines = ["Snapshot \(tag): \(trackCount) music tracks."]
    for section in sections {
      lines.append("")
      lines.append(section.lines.isEmpty ? "\(section.title): none" : "\(section.title):")
      lines += section.lines.map { "  \($0)" }
    }
    return lines.joined(separator: "\n")
  }
}

//
//  ArchiveNotices.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation

/// What a run noticed about how Music's plays behave, so a change in that is seen when it starts.
/// The fold rules do not change with a notice. A notice is a line for the person who runs `archive`.
package struct ArchiveNotices: Sendable {
  /// A snapshot where Music dropped this many counts or more is worth a line. The real history has
  /// 6 such snapshots (11 to 493 songs).
  package static let bulkDropThreshold = 10

  /// Findings that are rare in a real history, and how many this run added. Music did something it
  /// had not done before, or not for a long time.
  package var rare: [String: Int] = [:]
  /// Each snapshot of this run with many `countDecreased` findings, and how many.
  package var bulkDrops: [(tag: String, songs: Int)] = []
  /// Songs whose count in Music is above what the archive has seen, and the plays that are missing.
  /// Music raised the count and kept the play date, so a play has no date to be written under. A
  /// later play moves the date and brings the missing plays with it.
  package var pendingSongs = 0
  package var pendingPlays = 0

  /// The finding codes that `rare` counts.
  package static let rareCodes = [
    PlayFindingCode.countReset.rawValue, PlayFindingCode.dateForwardNoCount.rawValue,
  ]

  package init() {}

  package var lines: [String] {
    var lines = [String]()
    for (code, count) in rare.sorted(by: { $0.key < $1.key }) {
      lines.append("\(count) new \(code) finding(s). Music has rarely done this.")
    }
    for drop in bulkDrops {
      lines.append("\(drop.tag): Music dropped the count of \(drop.songs) song(s).")
    }
    if pendingSongs > 0 {
      lines.append(
        "\(pendingSongs) song(s) have \(pendingPlays) play(s) in Music's count that the archive has no date for."
      )
    }
    return lines
  }
}

extension Database {
  /// The notices for a run. The findings after `lastFindingID` are the ones the run wrote. A run
  /// that began with an empty archive is a rebuild, where every finding is new, so only the songs
  /// that are missing plays are noticed.
  package func archiveNotices(after lastFindingID: Int64, rebuild: Bool) throws -> ArchiveNotices {
    var notices = ArchiveNotices()
    if !rebuild {
      let codes = ArchiveNotices.rareCodes.map { _ in "?" }.joined(separator: ", ")
      let rare =
        try execute(
          query:
            "SELECT code, COUNT(*) FROM findings WHERE id > ? AND code IN (\(codes)) GROUP BY code",
          arguments: [.integer(lastFindingID)] + ArchiveNotices.rareCodes.map { .string($0) }
        ).first ?? []
      for row in rare {
        guard let code = row[0].value.string, let count = row[1].value.integer else { continue }
        notices.rare[code] = Int(count)
      }
      let drops =
        try execute(
          query:
            """
            SELECT tag, COUNT(*) FROM findings WHERE id > ? AND code = ?
            GROUP BY tag HAVING COUNT(*) >= ? ORDER BY tag
            """,
          arguments: [
            .integer(lastFindingID), .string(PlayFindingCode.countDecreased.rawValue),
            .integer(Int64(ArchiveNotices.bulkDropThreshold)),
          ]
        ).first ?? []
      for row in drops {
        guard let tag = row[0].value.string, let count = row[1].value.integer else { continue }
        notices.bulkDrops.append((tag, Int(count)))
      }
    }
    let pending =
      try execute(
        query:
          """
          SELECT COUNT(*), COALESCE(SUM(musiccount - seencount), 0) FROM playstate
          WHERE musiccount > seencount AND itunesid NOT IN (SELECT itunesid FROM successors)
          """,
        arguments: []
      ).first?.first ?? []
    if pending.count == 2 {
      notices.pendingSongs = Int(pending[0].value.integer ?? 0)
      notices.pendingPlays = Int(pending[1].value.integer ?? 0)
    }
    return notices
  }
}

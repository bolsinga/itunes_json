//
//  ArchiveQueryCommands.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import ArgumentParser
import Foundation
import iTunesArchive

/// The archive database that the commands that read it open.
struct ArchiveFileArguments: ParsableArguments {
  @Option(help: "The archive database to read.")
  var file: String = "itunes.db"

  func store() throws -> ArchiveStore {
    try ArchiveStore(file: URL(filePath: file))
  }
}

struct CountsCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "counts",
    abstract:
      "Print how many artists, albums and songs the archive has, and how often songs were played.",
    version: iTunesVersion
  )

  @OptionGroup var archive: ArchiveFileArguments

  func run() async throws {
    let store = try archive.store()
    let counts = try await store.counts()
    let years = try await store.playYears()
    await store.close()
    print(counts.text)
    if let first = years.first, let last = years.last { print("Plays from \(first) to \(last).") }
  }
}

struct TopCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "top",
    abstract: "Print the most played artists, albums or songs of the archive.",
    version: iTunesVersion
  )

  @Argument(help: "What to rank: artist, album or song.")
  var subject: RankingSubject

  @Option(help: "Only count the plays of this calendar year, in this machine's time zone.")
  var year: Int?

  @Option(help: "How many to print.")
  var limit: Int = 10

  @OptionGroup var archive: ArchiveFileArguments

  func validate() throws {
    guard limit > 0 else { throw ValidationError("The limit must be more than 0.") }
  }

  func run() async throws {
    let store = try archive.store()
    let items = try await store.top(subject, in: year.map { .year($0) } ?? .allTime, limit: limit)
    await store.close()
    if items.isEmpty { print("No plays.") }
    for item in items { print(item.text) }
  }
}

extension RankingSubject: ExpressibleByArgument {}

extension ArchiveCounts {
  var text: String {
    "\(artists) artist(s), \(albums) album(s), \(songs) song(s), \(plays) play(s)."
  }
}

extension RankedItem {
  /// The rank, the plays, and the title with its artist and album.
  var text: String {
    var line = "\(rank). \(title)"
    if let artist { line += " — \(artist)" }
    if let album { line += " — \(album)" }
    return "\(line) (\(plays) play(s))"
  }
}

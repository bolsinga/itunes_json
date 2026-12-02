//
//  CountsCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import ArgumentParser
import Foundation
import iTunesArchive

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

//
//  YearsCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import ArgumentParser
import Foundation
import iTunesArchive

struct YearsCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "years",
    abstract: "Print how often and for how long songs were played in each year of the archive.",
    version: iTunesVersion
  )

  @OptionGroup var archive: ArchiveFileArguments

  func run() async throws {
    let store = try archive.store()
    let years = try await store.playsPerYear()
    await store.close()
    if years.isEmpty { print("No plays.") }
    for year in years { print(year.text()) }
  }
}

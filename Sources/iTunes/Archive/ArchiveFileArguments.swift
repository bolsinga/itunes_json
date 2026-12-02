//
//  ArchiveFileArguments.swift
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

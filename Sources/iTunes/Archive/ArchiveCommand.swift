//
//  ArchiveCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 4/6/25.
//

import ArgumentParser
import Foundation
import iTunesArchive

struct ArchiveCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "archive",
    abstract: "Create or update the archive database from a git repository.",
    version: iTunesVersion
  )

  @Flag(help: "Pass true if the archive database should be emptied before running.")
  var clear: Bool = false

  @OptionGroup var repositoryArguments: RepositoryArguments
  var repository: Repository { repositoryArguments.repository }

  /// Output Directory for batch results.
  @Option(
    help: "The path at which to create the archive database.",
    transform: ({
      let url = URL(filePath: $0, directoryHint: .isDirectory)
      let manager = FileManager.default
      if !manager.fileExists(atPath: url.relativePath) {
        try manager.createDirectory(at: url, withIntermediateDirectories: true)
      }

      return url
    })
  )
  var outputDirectory: URL?

  /// Optional file name to use.
  @Option(help: "File name to use when outputDirectory is used.")
  var fileName: String = "itunes"

  /// Outputfile where data will be writen, if outputDirectory is not specified.
  private var outputFile: URL {
    return (outputDirectory ?? .currentDirectory()).appending(path: fileName)
      .appendingPathExtension("db")
  }

  /// Print the tracks whose persistent ID may have changed, read from every snapshot.
  @Flag(help: .hidden)
  var idChanges: Bool = false

  /// Compare the archive with a rebuild of its snapshots.
  @Flag(help: "Compare the archive with a rebuild of its snapshots, and fail if they differ.")
  var verify: Bool = false

  private var archive: GitArchive { GitArchive(file: outputFile, repository: repository) }

  /// Rebuilds every snapshot into a new file and compares it with the archive.
  private func runVerify() async throws {
    guard FileManager.default.fileExists(atPath: outputFile.path) else {
      throw ValidationError("There is no archive at \(outputFile.path).")
    }
    let summary = try await archive.verify()
    print(
      "The archive is equal to a rebuild of \(summary.applied) snapshot(s), through \(summary.lastTag ?? "none")."
    )
  }

  func validate() throws {
    if !idChanges && outputDirectory == nil {
      throw ValidationError("Missing expected argument '--output-directory <output-directory>'")
    }
  }

  private func runIDChanges() async throws {
    let changes = try await repository.idChanges()
    print("\(changes.count) track(s) whose persistent ID may have changed.")
    for change in changes { print(change.text) }
  }

  func run() async throws {
    if idChanges { return try await runIDChanges() }
    if verify { return try await runVerify() }
    let summary = try await (clear ? archive.createArchive() : archive.updateArchive())
    print(summary.text)
  }
}

//
//  FolderChangesTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/24/26.
//

import Foundation
import Testing

@testable import iTunesUI

struct FolderChangesTests {
  private func makeDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(
      path: "FolderChangesTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  @Test(.timeLimit(.minutes(1))) func aNewFileAndOneRenamedOverItAreChanges() async throws {
    let directory = try makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    var changes = FolderChanges.stream(of: directory).makeAsyncIterator()
    let archive = directory.appending(path: "itunes.db")

    // An update makes and removes its journal beside the archive.
    try Data([1]).write(to: archive)
    #expect(await changes.next() != nil)

    // A create renames a new file over the old one.
    let made = directory.appending(path: "made.db")
    try Data([2]).write(to: made)
    #expect(rename(made.path, archive.path) == 0)
    #expect(await changes.next() != nil)
  }

  @Test func aFolderThatIsNotThereHasNoChanges() async {
    var changes = FolderChanges.stream(
      of: FileManager.default.temporaryDirectory.appending(path: "none-\(UUID().uuidString)")
    ).makeAsyncIterator()
    #expect(await changes.next() == nil)
  }
}

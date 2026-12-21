//
//  ArchiveCommands.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesUI

extension FocusedValues {
  /// What the front window can do. `nil` means there is no window, and the commands are disabled.
  @Entry var archiveActions: ArchiveActions?
}

struct ArchiveCommands: Commands {
  @FocusedValue(\.archiveActions) private var actions

  var body: some Commands {
    CommandMenu(Text("Archive", comment: "The menu of the archive database.")) {
      Button {
        actions?.create?()
      } label: {
        Text(
          "Create Archive Database…",
          comment: "A menu item that creates the archive database from the snapshots.")
      }
      .disabled(actions?.create == nil)
      Button {
        actions?.update?()
      } label: {
        Text(
          "Update Archive Database",
          comment: "A menu item that updates the archive database with the newer snapshots.")
      }
      .disabled(actions?.update == nil)
    }
  }
}

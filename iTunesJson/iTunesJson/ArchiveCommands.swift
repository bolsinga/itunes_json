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
    CommandMenu("Archive") {
      Button("Create Archive Database…") { actions?.create?() }
        .disabled(actions?.create == nil)
      Button("Update Archive Database") { actions?.update?() }
        .disabled(actions?.update == nil)
    }
  }
}

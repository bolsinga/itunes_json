//
//  ArchiveWindow.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesArchive

/// The archive window for a host that has just a location. It makes a new model when the location
/// changes. A host that keeps a model of its own uses `ArchiveWindowView` with it.
public struct ArchiveWindow: View {
  let file: URL
  let maintainer: (any ArchiveMaintaining)?

  @State private var model: ArchiveWindowModel?

  public init(file: URL, maintainer: (any ArchiveMaintaining)? = nil) {
    self.file = file
    self.maintainer = maintainer
  }

  public var body: some View {
    Group {
      if let model {
        ArchiveWindowView(state: model.state, actions: model.actions, archive: model.archive)
      } else {
        ProgressView()
      }
    }
    .task(id: file) {
      let model = ArchiveWindowModel(file: file, maintainer: maintainer)
      self.model = model
      await model.load()
    }
  }
}

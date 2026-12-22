//
//  ArchiveActions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import iTunesArchive

/// What a person can ask of the window right now. `nil` means the action is not available.
public struct ArchiveActions {
  public var create: (() -> Void)?
  public var update: (() -> Void)?
  public var cancel: (() -> Void)?

  init(
    create: (() -> Void)? = nil, update: (() -> Void)? = nil, cancel: (() -> Void)? = nil
  ) {
    self.create = create
    self.update = update
    self.cancel = cancel
  }
}

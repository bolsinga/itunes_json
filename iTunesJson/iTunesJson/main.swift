//
//  main.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 11/30/26.
//

import Foundation
import iTunes

extension CommandLine {
  /// The LaunchAgent and Terminal pass `tunes` arguments. Launching from the Dock or Finder passes
  /// none, though Xcode and `open` may add `-NSTreatUnknownArgumentsAsOpen`, which is not a `tunes`
  /// argument.
  fileprivate static var isTool: Bool {
    arguments.count > 1 && !arguments[1].contains("NSTreatUnknownArgumentsAsOpen")
  }
}

if CommandLine.isTool {
  await iTunes.Program.asyncMain()
} else {
  ITunesJsonApp.main()
}

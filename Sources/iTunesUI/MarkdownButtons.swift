//
//  MarkdownButtons.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// The Copy and Export buttons of a report, for the actions that are given.
struct MarkdownButtons: View {
  let copy: (() -> Void)?
  let export: (() -> Void)?

  var body: some View {
    if let copy {
      Button(action: copy) {
        Text("Copy", bundle: #bundle, comment: "A button that copies the report as Markdown.")
      }
    }
    if let export {
      Button(action: export) {
        Text("Export…", bundle: #bundle, comment: "A button that saves the report as Markdown.")
      }
    }
  }
}

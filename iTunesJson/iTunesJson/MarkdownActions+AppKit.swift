//
//  MarkdownActions+AppKit.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 12/2/26.
//

#if canImport(AppKit)
  import AppKit
  import UniformTypeIdentifiers
  import iTunesUI

  extension MarkdownAction {
    /// Puts the Markdown on the general pasteboard.
    static let copyToPasteboard = MarkdownAction { markdown in
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(markdown, forType: .string)
    }

    /// Asks where to save the Markdown, and writes it there.
    static let saveToFile = MarkdownAction { markdown in
      let panel = NSSavePanel()
      panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
      panel.nameFieldStringValue = String(
        localized: "Top Plays.md",
        comment: "The name a report is saved as, unless another is chosen.")
      guard panel.runModal() == .OK, let url = panel.url else { return }
      do {
        try markdown.write(to: url, atomically: true, encoding: .utf8)
      } catch {
        NSAlert(error: error).runModal()
      }
    }
  }
#endif

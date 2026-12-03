//
//  MarkdownActions.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI

/// What a host does with Markdown. Two actions are equal, so a host that sets the same kind of
/// action again does not make the views that read it update. A host sets one that does not change
/// what it does for as long as the app runs, such as the pasteboard.
public struct MarkdownAction: Equatable, Sendable {
  public let perform: @MainActor @Sendable (String) -> Void

  public init(_ perform: @escaping @MainActor @Sendable (String) -> Void) {
    self.perform = perform
  }

  public static func == (lhs: MarkdownAction, rhs: MarkdownAction) -> Bool { true }
}

extension EnvironmentValues {
  /// Puts Markdown on the pasteboard. No SwiftUI call does that on every platform, so the host
  /// sets it. The view shows no copy button when it is `nil`.
  @Entry public var copyMarkdown: MarkdownAction?

  /// Saves Markdown to a file or shares it. The view shows no export button when it is `nil`.
  @Entry public var exportMarkdown: MarkdownAction?
}

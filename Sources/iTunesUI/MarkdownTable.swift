//
//  MarkdownTable.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation

/// A Markdown table, from columns and rows of cells that are already formatted. A `|` in a cell is
/// escaped, so a name with one does not split its row.
///
///     var table = MarkdownTable(columns: [.init("Year"), .init("Songs", alignment: .trailing)])
///     table.append(["2004", "1,204"])
///     lines += table.lines
struct MarkdownTable {
  enum Alignment {
    case leading
    case trailing
  }

  struct Column {
    var title: String
    var alignment: Alignment

    init(_ title: String, alignment: Alignment = .leading) {
      self.title = title
      self.alignment = alignment
    }
  }

  var columns: [Column]
  private(set) var rows: [[String]] = []

  init(columns: [Column]) {
    self.columns = columns
  }

  mutating func append(_ cells: [String]) {
    rows.append(cells)
  }

  /// The heading, the line of the alignments, and a line for each row.
  var lines: [String] {
    [Self.line(columns.map(\.title))]
      + [
        "|"
          + columns.map {
            switch $0.alignment {
            case .leading: "---|"
            case .trailing: "---:|"
            }
          }.joined()
      ] + rows.map(Self.line)
  }

  private static func line(_ cells: [String]) -> String {
    "| " + cells.map { $0.replacing("|", with: "\\|") }.joined(separator: " | ") + " |"
  }
}

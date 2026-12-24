//
//  ChartTooltip.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI

/// The text of a tooltip, with no place.
struct ChartTooltip: View {
  let content: ChartTooltipContent

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(content.title).bold()
      ForEach(content.lines, id: \.self) { Text($0).foregroundStyle(.secondary) }
    }
    .font(.caption)
    .padding(6)
    .background(.regularMaterial, in: .rect(cornerRadius: 6))
    .shadow(radius: 2)
    .fixedSize()
  }
}

//
//  ChangeScaleHeader.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI

/// The marks of the scale, over the bars.
struct ChangeScaleHeader: View {
  var body: some View {
    GeometryReader { geometry in
      ForEach(ChangeScale.ticks, id: \.ratio) { tick in
        Text(tick.label)
          .font(.caption2)
          .foregroundStyle(.secondary)
          .fixedSize()
          .position(
            x: ChangeScale.x(of: tick.ratio, in: geometry.size.width),
            y: geometry.size.height / 2)
      }
    }
    .frame(height: 16)
    .accessibilityHidden(true)
  }
}

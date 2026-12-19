//
//  StripedFill.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI

/// What an estimate is filled with: a light fill with diagonal stripes of the accent color over it.
enum StripedFill {
  /// The fill under the stripes.
  static let base = Color.accentColor.opacity(0.15)
  static let spacing: CGFloat = 5

  /// The stripes in a rectangle, going up to the right at 45 degrees. They are on one grid, so a
  /// stripe goes on from one bar to the next at the same place, and they are clipped to the
  /// rectangle.
  static func draw(stripes rect: CGRect, in context: GraphicsContext) {
    var inside = context
    inside.clip(to: Path(rect))
    var lines = Path()
    var x = ((rect.minX - rect.height) / spacing).rounded(.down) * spacing
    while x < rect.maxX {
      lines.move(to: CGPoint(x: x, y: rect.maxY))
      lines.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
      x += spacing
    }
    inside.stroke(lines, with: .color(.accentColor.opacity(0.65)), lineWidth: 1.5)
  }
}

/// A small square of the fill, for the note that says what the stripes are.
struct StripedSwatch: View {
  var body: some View {
    Canvas { context, size in
      let rect = CGRect(origin: .zero, size: size)
      context.fill(Path(rect), with: .color(StripedFill.base))
      StripedFill.draw(stripes: rect, in: context)
    }
  }
}

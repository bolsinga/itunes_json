//
//  DottedFill.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

/// What the songs added in bulk are filled with: a light fill of a color with dots of it over it.
/// Stripes mean an estimate, so this is another pattern.
enum DottedFill {
  static let spacing: CGFloat = 5
  static let radius: CGFloat = 1.2

  /// The fill under the dots.
  static func base(_ color: Color) -> Color { color.opacity(0.2) }

  /// The dots in a rectangle, on one grid, so that they line up from one bar to the next, and
  /// clipped to the rectangle.
  static func draw(dots rect: CGRect, color: Color, in context: GraphicsContext) {
    var inside = context
    inside.clip(to: Path(rect))
    var dots = Path()
    var y = (rect.minY / spacing).rounded(.down) * spacing
    var odd = false
    while y < rect.maxY + spacing {
      // Every other row is half a step along, so the dots are not in columns.
      var x = (rect.minX / spacing).rounded(.down) * spacing + (odd ? spacing / 2 : 0)
      while x < rect.maxX + spacing {
        dots.addEllipse(
          in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        x += spacing
      }
      y += spacing
      odd.toggle()
    }
    inside.fill(dots, with: .color(color))
  }
}

/// A small square of the fill, for the legend that says what the dots are.
struct DottedSwatch: View {
  let color: Color

  var body: some View {
    Canvas { context, size in
      let rect = CGRect(origin: .zero, size: size)
      context.fill(Path(rect), with: .color(DottedFill.base(color)))
      DottedFill.draw(dots: rect, color: color, in: context)
    }
  }
}

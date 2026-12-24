//
//  PlacedTooltip.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI

/// A tooltip above a point, on its right, and on its left near the right of the container. Its
/// middle is worked out from its measured size, and it stays in the container.
struct PlacedTooltip: View {
  let content: ChartTooltipContent
  /// The point that the tooltip is for, in the coordinates of the container.
  let anchor: CGPoint
  let container: CGSize
  /// Until it is measured, a size that is not 0.
  @State private var size = CGSize(width: 160, height: 40)

  /// How far the tooltip is from the point.
  static let gap: CGFloat = 14

  /// The middle of a tooltip of a size for a point in a container.
  static func center(anchor: CGPoint, size: CGSize, container: CGSize) -> CGPoint {
    let flip = anchor.x > container.width * 0.6
    let x = flip ? anchor.x - gap - size.width / 2 : anchor.x + gap + size.width / 2
    return CGPoint(
      x: min(max(x, size.width / 2), max(container.width - size.width / 2, size.width / 2)),
      y: max(anchor.y - gap - size.height / 2, size.height / 2))
  }

  var body: some View {
    ChartTooltip(content: content)
      .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
      .position(Self.center(anchor: anchor, size: size, container: container))
      .allowsHitTesting(false)
  }
}

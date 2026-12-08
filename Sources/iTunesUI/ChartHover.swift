//
//  ChartHover.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Charts
import SwiftUI

/// What a tooltip of a chart says: a title and the lines under it.
struct ChartTooltipContent: Equatable {
  var title: String
  var lines: [String]
}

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

/// The bar that the pointer is on, in the coordinates of the overlay.
private struct HoveredBar: Equatable {
  let key: String
  let minX: CGFloat
  let maxX: CGFloat
}

private struct BarHoverOverlay: View {
  let proxy: ChartProxy
  let content: (String) -> ChartTooltipContent?
  @State private var hovered: HoveredBar?

  var body: some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame {
        let frame = geometry[plot]
        ZStack(alignment: .topLeading) {
          Color.clear.contentShape(Rectangle())
            .onContinuousHover { phase in
              switch phase {
              case .active(let location):
                let found = bar(at: location, in: frame)
                if found != hovered { hovered = found }
              case .ended:
                if hovered != nil { hovered = nil }
              }
            }
          if let hovered, let text = content(hovered.key) {
            Rectangle().stroke(Color.primary.opacity(0.5), lineWidth: 1)
              .frame(width: hovered.maxX - hovered.minX, height: frame.height)
              .position(x: (hovered.minX + hovered.maxX) / 2, y: frame.midY)
              .allowsHitTesting(false)
            PlacedTooltip(
              content: text, anchor: CGPoint(x: (hovered.minX + hovered.maxX) / 2, y: frame.minY),
              container: geometry.size)
          }
        }
      }
    }
  }

  /// The bar of the category under the pointer. The positions of the chart are of its plot, so
  /// the pointer is moved into the plot, and the bar is moved back into the overlay.
  private func bar(at location: CGPoint, in frame: CGRect) -> HoveredBar? {
    guard frame.contains(location),
      let key = proxy.value(atX: location.x - frame.minX, as: String.self),
      let range = proxy.positionRange(forX: key)
    else { return nil }
    return HoveredBar(
      key: key, minX: frame.minX + range.lowerBound, maxX: frame.minX + range.upperBound)
  }
}

extension View {
  /// Outlines the bar of a chart that the pointer is on, and says what it is. The chart has the
  /// category of its bars as a string on its x axis.
  /// - Parameter content: What a bar says, from its category. nil says nothing.
  func barHover(_ content: @escaping (String) -> ChartTooltipContent?) -> some View {
    chartOverlay { proxy in BarHoverOverlay(proxy: proxy, content: content) }
  }
}

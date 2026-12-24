//
//  ChartHover.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Charts
import SwiftUI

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

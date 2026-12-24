//
//  DottedSwatch.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import SwiftUI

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

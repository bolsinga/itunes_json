//
//  StripedSwatch.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import SwiftUI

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

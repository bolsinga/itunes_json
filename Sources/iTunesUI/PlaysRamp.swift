//
//  PlaysRamp.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/8/26.
//

import SwiftUI

/// The colors of a count of plays in a grid: one blue, from pale to dark on a light background and
/// from dim to bright on a dark one, so more plays is always more contrast with the background.
enum PlaysRamp {
  /// How dark a count is, 0 for no plays to 1 for the most plays of a grid. The square root keeps
  /// the many small counts from all being the palest step, and the busiest cell of a grid is
  /// always the darkest, so it does not change with how many cells are shown.
  static func shade(plays: Int, busiest: Int) -> Double {
    shade(plays: Double(plays), busiest: Double(busiest))
  }

  /// How dark a count is that has an estimate in it, which can be a fraction of a play.
  static func shade(plays: Double, busiest: Double) -> Double {
    guard plays > 0, busiest > 0 else { return 0 }
    return min((plays / busiest).squareRoot(), 1)
  }

  /// The fill of a cell of a shade.
  static func fill(_ shade: Double, dark: Bool) -> Color {
    let (low, high): ((Double, Double, Double), (Double, Double, Double)) =
      dark ? ((0.16, 0.22, 0.30), (0.40, 0.65, 0.95)) : ((0.86, 0.91, 0.98), (0.10, 0.31, 0.60))
    return Color(
      red: low.0 + (high.0 - low.0) * shade, green: low.1 + (high.1 - low.1) * shade,
      blue: low.2 + (high.2 - low.2) * shade)
  }

  /// The text on a cell, which is the color that has contrast with its fill.
  static func text(_ shade: Double, dark: Bool) -> Color {
    dark ? (shade > 0.6 ? .black : .white) : (shade > 0.5 ? .white : .black)
  }
}

//
//  GammaPrior.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/19/26.
//

import Foundation

/// What a typical artist or album plays like, as a Gamma distribution of its share of all the
/// plays: its mean is `shape / rate`, and a larger `shape` means the items differ less. It is the
/// starting guess that a few plays move a little and many plays move a lot (RFC 0008, Step 3).
package struct GammaPrior: Sendable, Hashable {
  package var shape: Double
  /// In plays: the prior counts as much as `rate` plays of the library.
  package var rate: Double

  package init(shape: Double, rate: Double) {
    self.shape = shape
    self.rate = rate
  }

  var mean: Double { shape / rate }
}

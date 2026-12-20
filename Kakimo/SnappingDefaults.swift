import Foundation
import KakimoKit

/// The snapping settings saved in the user defaults, shared by every window.
enum SnappingDefaults {
  /// The key of whether shape ends snap to the grid.
  static let snapsToGridKey = "snapsToGrid"
  /// The key of whether shape directions snap to 15° steps.
  static let snapsAnglesKey = "snapsAngles"
  /// The key of the grid tolerance, from 0 to 1.
  static let gridToleranceKey = "gridSnapTolerance"
  /// The key of the rotation tolerance, from 0 to 1.
  static let angleToleranceKey = "angleSnapTolerance"
  /// The key of whether recognized shapes snap to the grid.
  static let snapsRecognizedShapesKey = "snapsRecognizedShapes"

  /// How close to a grid line, as a share of half a cell, a point must be to snap.
  static var gridTolerance: Double {
    UserDefaults.standard.object(forKey: gridToleranceKey) as? Double
      ?? Snapping.defaultGridTolerance
  }

  /// How close to a 15° step, as a share of half a step, a direction must be to snap.
  static var angleTolerance: Double {
    UserDefaults.standard.object(forKey: angleToleranceKey) as? Double
      ?? Snapping.defaultAngleTolerance
  }

  /// Whether the shape recognizer snaps the corners of the shapes it draws to the grid.
  static var snapsRecognizedShapes: Bool {
    UserDefaults.standard.bool(forKey: snapsRecognizedShapesKey)
  }
}

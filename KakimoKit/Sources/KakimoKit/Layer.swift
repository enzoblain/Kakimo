import Foundation

/// A named group of strokes on a page that can be shown or hidden as a whole.
///
/// A page stacks its layers from bottom to top; strokes drawn later sit above earlier ones
/// within a layer, and layers above cover layers below.
public struct Layer: Identifiable, Hashable, Sendable {
  /// Identifies the layer on its page, stable across renames and reordering.
  public let id: UUID

  /// The name shown in the layers panel; "Layer 1" in the user's language by default.
  public var name: String

  /// Whether the layer is drawn. A hidden layer keeps its strokes.
  public var isVisible: Bool

  /// The strokes, in drawing order.
  public var strokes: [Stroke]

  /// Creates a layer.
  ///
  /// - Parameters:
  ///   - id: The layer's identity; a new one by default.
  ///   - name: The name shown in the layers panel; "Layer 1" in the user's language by default.
  ///   - isVisible: Whether the layer is drawn.
  ///   - strokes: The strokes, in drawing order.
  public init(
    id: UUID = UUID(), name: String? = nil,
    isVisible: Bool = true, strokes: [Stroke] = []
  ) {
    self.id = id
    self.name = name ?? String(format: localized("Layer %lld"), 1)
    self.isVisible = isVisible
    self.strokes = strokes
  }
}

/// What lists of layers show of a layer: its identity, name and visibility, without its strokes.
public struct LayerOutline: Identifiable, Hashable, Sendable {
  /// The layer's identity.
  public let id: UUID
  /// The layer's name.
  public let name: String
  /// Whether the layer is drawn.
  public let isVisible: Bool

  /// The outline of a layer.
  ///
  /// - Parameter layer: The layer it describes.
  public init(_ layer: Layer) {
    id = layer.id
    name = layer.name
    isVisible = layer.isVisible
  }
}

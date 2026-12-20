/// The user's choices about opening documents, scrolling and night mode colors.
public struct GeneralSettings: Codable, Equatable, Sendable {
  /// Whether drawing on the last page adds an empty page after it.
  public var autoAddsLastPage: Bool
  /// Whether the app opens the most recent document when it starts.
  public var reopensLastDocument: Bool
  /// Extra room scrolled past the pages on every side, in points.
  public var extraScroll: Double
  /// The color of paper in night mode, as red, green, blue and alpha.
  public var nightPaper: [Double]
  /// The color of ink in night mode, as red, green, blue and alpha.
  public var nightInk: [Double]

  /// The largest extra scroll space, in points.
  public static let extraScrollRange: ClosedRange<Double> = 0...2000

  /// Creates settings; the defaults give plain inversion and no extra space.
  public init(
    autoAddsLastPage: Bool = false, reopensLastDocument: Bool = false, extraScroll: Double = 0,
    nightPaper: [Double] = [0, 0, 0, 1], nightInk: [Double] = [1, 1, 1, 1]
  ) {
    self.autoAddsLastPage = autoAddsLastPage
    self.reopensLastDocument = reopensLastDocument
    self.extraScroll = min(
      max(extraScroll, Self.extraScrollRange.lowerBound), Self.extraScrollRange.upperBound)
    self.nightPaper = nightPaper.count >= 3 ? nightPaper : [0, 0, 0, 1]
    self.nightInk = nightInk.count >= 3 ? nightInk : [1, 1, 1, 1]
  }

  /// Decodes settings, keeping the default for any field the saved data lacks.
  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    let base = GeneralSettings()
    self.init(
      autoAddsLastPage: try values.decodeIfPresent(Bool.self, forKey: .autoAddsLastPage)
        ?? base.autoAddsLastPage,
      reopensLastDocument: try values.decodeIfPresent(Bool.self, forKey: .reopensLastDocument)
        ?? base.reopensLastDocument,
      extraScroll: try values.decodeIfPresent(Double.self, forKey: .extraScroll)
        ?? base.extraScroll,
      nightPaper: try values.decodeIfPresent([Double].self, forKey: .nightPaper)
        ?? base.nightPaper,
      nightInk: try values.decodeIfPresent([Double].self, forKey: .nightInk) ?? base.nightInk)
  }
}

/// How night mode maps a page to the chosen paper and ink colors with the compositing steps a
/// view can apply: invert, multiply by a color, blend a color with "difference", then add a
/// color. A pixel of inverted value `v` (0 for white paper, 1 for black ink) becomes
/// `paper + (ink - paper) × v` in every channel, whichever of the two colors is lighter.
public struct NightRecolor: Equatable, Sendable {
  /// The color the inverted page is multiplied by: `|ink - paper|` per channel.
  public var multiply: [Double]
  /// The color blended with "difference": the paper where the ink is darker, 0 elsewhere.
  public var difference: [Double]
  /// The color added last: the paper where the ink is lighter, 0 elsewhere.
  public var add: [Double]

  /// Works out the steps for a paper and an ink color.
  ///
  /// - Parameters:
  ///   - paper: Red, green and blue of the paper, from 0 to 1.
  ///   - ink: Red, green and blue of the ink, from 0 to 1.
  public init(paper: [Double], ink: [Double]) {
    multiply = (0..<3).map { abs(ink[$0] - paper[$0]) }
    difference = (0..<3).map { ink[$0] < paper[$0] ? paper[$0] : 0 }
    add = (0..<3).map { ink[$0] < paper[$0] ? 0 : paper[$0] }
  }

  /// The color a channel value becomes, as the compositing steps compute it.
  ///
  /// - Parameters:
  ///   - value: The channel's value after inversion, from 0 to 1.
  ///   - channel: 0, 1 or 2 for red, green or blue.
  /// - Returns: The displayed value.
  public func apply(_ value: Double, channel: Int) -> Double {
    min(abs(difference[channel] - multiply[channel] * value) + add[channel], 1)
  }
}

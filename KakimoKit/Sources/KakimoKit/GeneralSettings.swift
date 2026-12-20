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

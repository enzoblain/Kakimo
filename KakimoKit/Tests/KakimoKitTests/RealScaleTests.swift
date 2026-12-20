import Testing

@testable import KakimoKit

@Suite struct RealScaleTests {
  @Test func calibrationGivesPointsPerInch() throws {
    // A 100 mm bar drawn 360 points long means 360 / 100 * 25.4 points per inch.
    let ppi = try #require(RealScale.screenPointsPerInch(barLength: 360, referenceMillimetres: 100))
    #expect(abs(ppi - 91.44) < 1e-9)
    #expect(RealScale.screenPointsPerInch(barLength: 0, referenceMillimetres: 100) == nil)
    #expect(RealScale.screenPointsPerInch(barLength: 360, referenceMillimetres: 0) == nil)
  }

  @Test func zoomMakesPageRealSize() throws {
    let zoom = try #require(RealScale.zoom(screenPointsPerInch: 91.44))
    #expect(abs(zoom - 1.27) < 1e-9)
    // At that zoom, 100 mm of page measures the calibrated bar.
    #expect(abs(RealScale.length(millimetres: 100, atZoom: zoom) - 360) < 1e-9)
    #expect(RealScale.zoom(screenPointsPerInch: 0) == nil)
    #expect(RealScale.zoom(screenPointsPerInch: 10_000) == Zoom.maximum)
  }
}

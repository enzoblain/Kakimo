import Foundation
import Testing

@testable import KakimoKit

@Suite struct ToolbarLayoutTests {
  @Test func defaultShowsEveryControlOnce() {
    let layout = ToolbarLayout()
    #expect(layout.controls == ToolbarControl.allCases)
    #expect(layout.hiddenControls.isEmpty)
  }

  @Test func hidingAndShowingAppendsAtTheEnd() {
    var layout = ToolbarLayout()
    layout.setShown(.style, false)
    #expect(!layout.controls.contains(.style))
    #expect(layout.hiddenControls == [.style])
    layout.setShown(.style, true)
    #expect(layout.controls.last == .style)
    layout.setShown(.style, true)
    #expect(layout.controls.filter { $0 == .style }.count == 1)
  }

  @Test func movingForwardAndBackward() {
    var layout = ToolbarLayout(controls: [.tools, .shapes, .selection, .style])
    layout.move(from: IndexSet(integer: 0), to: 3)
    #expect(layout.controls == [.shapes, .selection, .tools, .style])
    layout.move(from: IndexSet(integer: 3), to: 0)
    #expect(layout.controls == [.style, .shapes, .selection, .tools])
  }

  @Test func repeatedControlsAreDropped() {
    #expect(ToolbarLayout(controls: [.tools, .tools, .style]).controls == [.tools, .style])
  }

  @Test func resetKeepsToolboxSettings() {
    var layout = ToolbarLayout(
      controls: [.tools], showsToolbox: true, toolboxPlacement: ToolboxPlacement(x: 0.5, y: 0.5))
    layout.resetControls()
    #expect(layout.controls == ToolbarControl.allCases)
    #expect(layout.showsToolbox)
    #expect(layout.toolboxPlacement == ToolboxPlacement(x: 0.5, y: 0.5))
  }

  @Test func layoutSurvivesEncoding() throws {
    let layout = ToolbarLayout(
      controls: [.layers, .tools], showsToolbox: true,
      toolboxPlacement: ToolboxPlacement(x: 0.3, y: 0.9))
    let decoded = try JSONDecoder().decode(ToolbarLayout.self, from: JSONEncoder().encode(layout))
    #expect(decoded == layout)
  }

  @Test func unknownControlsAreIgnoredWhenReading() throws {
    let json = Data(#"{"controls":["tools","gone","layers"],"showsToolbox":true}"#.utf8)
    let layout = try JSONDecoder().decode(ToolbarLayout.self, from: json)
    #expect(layout.controls == [.tools, .layers])
    #expect(layout.showsToolbox)
    #expect(layout.toolboxPlacement == .default)
  }

  @Test func placementIsClampedAndRoundTripsThroughPoints() {
    #expect(ToolboxPlacement(x: -1, y: 4) == ToolboxPlacement(x: 0, y: 1))
    let container = (width: 800.0, height: 600.0)
    let size = (width: 100.0, height: 200.0)
    let placement = ToolboxPlacement.placement(origin: (x: 350, y: 100), size: size, in: container)
    let origin = placement.origin(of: size, in: container)
    #expect(abs(origin.x - 350) < 1e-9 && abs(origin.y - 100) < 1e-9)
    let off = ToolboxPlacement.placement(origin: (x: 2000, y: -50), size: size, in: container)
    #expect(off == ToolboxPlacement(x: 1, y: 0))
  }

  @Test func placementInAContainerSmallerThanTheToolboxIsTheCorner() {
    let origin = ToolboxPlacement(x: 0.7, y: 0.7).origin(
      of: (width: 100, height: 100), in: (width: 50, height: 50))
    #expect(origin.x == 0 && origin.y == 0)
  }
}

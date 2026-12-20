import Foundation
import Testing

@testable import KakimoKit

struct SnappingTests {
  @Test func gridSnapsToNearestIntersection() {
    let snapped = Snapping.snapToGrid(StrokePoint(x: 31, y: 12, time: 2), spacing: 10)
    #expect(snapped.x == 30)
    #expect(snapped.y == 10)
    #expect(snapped.time == 2)
  }

  @Test func zeroSpacingLeavesPointAlone() {
    let point = StrokePoint(x: 3.3, y: 4.4)
    #expect(Snapping.snapToGrid(point, spacing: 0) == point)
  }

  @Test func gridAndDotPapersGiveTheirSpacing() {
    let spacing = 20.0
    for style in [PageBackground.Style.grid, .dots] {
      let paper = PageBackground(style: style, spacing: spacing)
      #expect(Snapping.gridSpacing(for: paper) == spacing)
      // A PDF hides the pattern, so the default grid applies.
      #expect(Snapping.gridSpacing(for: paper, showsPDF: true) == Snapping.defaultGridSpacing)
    }
    for style in [PageBackground.Style.plain, .ruled, .ruledWithMargin, .isometric] {
      let paper = PageBackground(style: style, spacing: spacing)
      #expect(Snapping.gridSpacing(for: paper) == Snapping.defaultGridSpacing)
    }
  }

  @Test func angleSnapsToFifteenDegreesKeepingLength() {
    let anchor = StrokePoint(x: 100, y: 100)
    // About 17° below the horizontal, 50 points away.
    let angle = 17 * Double.pi / 180
    let raw = StrokePoint(x: 100 + 50 * cos(angle), y: 100 + 50 * sin(angle))
    let snapped = Snapping.snapAngle(raw, around: anchor)
    let expected = 15 * Double.pi / 180
    #expect(abs(snapped.x - (100 + 50 * cos(expected))) < 1e-9)
    #expect(abs(snapped.y - (100 + 50 * sin(expected))) < 1e-9)
  }

  @Test func angleSnapAtAnchorDoesNothing() {
    let anchor = StrokePoint(x: 5, y: 5)
    #expect(Snapping.snapAngle(anchor, around: anchor) == anchor)
  }

  @Test func scalarAngleRoundsToStep() {
    #expect(abs(Snapping.snapAngle(0.3) - Snapping.angleStep) < 1e-12)
  }
}

struct SetSquareTests {
  @Test func edgesFormARightTriangle() {
    let square = SetSquare(origin: (10, 10), angle: 0, legLength: 100)
    let corners = square.vertices
    #expect(corners[1].x == 110 && abs(corners[1].y - 10) < 1e-9)
    #expect(abs(corners[2].x - 10) < 1e-9 && abs(corners[2].y - 110) < 1e-9)
    #expect(square.edges.count == 3)
  }

  @Test func containsTellsInsideFromOutside() {
    let square = SetSquare(origin: (0, 0), angle: 0, legLength: 100)
    #expect(square.contains((20, 20)))
    #expect(!square.contains((80, 80)))
    #expect(!square.contains((-5, 10)))
  }

  @Test func nearestEdgeRespectsTolerance() throws {
    let square = SetSquare(origin: (0, 0), angle: 0, legLength: 100)
    let edge = try #require(square.nearestEdge(to: (50, 3), tolerance: 5))
    #expect(edge == square.edges[0])
    #expect(square.nearestEdge(to: (30, 30), tolerance: 5) == nil)
  }

  @Test func strokeFollowsTheEdgeOfARotatedSquare() throws {
    let square = SetSquare(origin: (0, 0), angle: 0, legLength: 100).rotated(
      to: 40 * .pi / 180, snapped: true)
    #expect(abs(square.angle - 45 * .pi / 180) < 1e-9)
    let edge = square.edges[0]
    let stroke = try #require(
      SetSquare.stroke(
        along: edge, from: StrokePoint(x: 20, y: 30), to: StrokePoint(x: 60, y: 50)))
    for point in stroke.points {
      #expect(edge.distance(to: (point.x, point.y)) < 1e-9)
    }
  }

  @Test func strokeStopsAtTheEndOfTheEdge() throws {
    let edge = SetSquare(origin: (0, 0), angle: 0, legLength: 100).edges[0]
    let stroke = try #require(
      SetSquare.stroke(along: edge, from: StrokePoint(x: 10, y: 4), to: StrokePoint(x: 500, y: 9)))
    #expect(stroke.points.last?.x == 100)
    #expect(stroke.points.allSatisfy { abs($0.y) < 1e-9 })
  }
}

struct CompassTests {
  @Test func arcStaysOnTheCircle() throws {
    let compass = Compass(center: (50, 60), radius: 30)
    let stroke = try #require(compass.arc(from: 0, to: .pi))
    for point in stroke.points {
      let distance = hypot(point.x - 50, point.y - 60)
      #expect(abs(distance - 30) < 1e-9)
    }
    #expect(abs(stroke.points[0].x - 80) < 1e-9)
    #expect(abs((stroke.points.last?.x ?? 0) - 20) < 1e-9)
  }

  @Test func fullTurnClosesTheCircle() throws {
    let stroke = try #require(Compass(center: (0, 0), radius: 10).arc(from: 0, to: 2 * .pi))
    let first = stroke.points[0]
    let last = try #require(stroke.points.last)
    #expect(hypot(first.x - last.x, first.y - last.y) < 1e-9)
  }

  @Test func emptySweepOrRadiusDrawsNothing() {
    #expect(Compass(center: (0, 0), radius: 10).arc(from: 1, to: 1) == nil)
    #expect(Compass(center: (0, 0), radius: 0).arc(from: 0, to: 1) == nil)
  }

  @Test func unwrappedAngleKeepsGrowingPastTheSeam() {
    let next = Compass.unwrapped(-3.0, after: 3.0)
    #expect(abs(next - (2 * .pi - 3.0)) < 1e-12)
  }

  @Test func hitTestUsesTolerance() {
    let compass = Compass(center: (0, 0), radius: 10)
    #expect(compass.isOnCircle((10.5, 0), tolerance: 1))
    #expect(!compass.isOnCircle((13, 0), tolerance: 1))
  }
}

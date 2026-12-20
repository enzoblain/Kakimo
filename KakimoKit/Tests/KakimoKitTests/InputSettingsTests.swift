import Foundation
import Testing

@testable import KakimoKit

@Suite struct InputSettingsTests {
  @Test func primaryTipAndLeftClickAreNotRemappable() {
    #expect(InputButton.resolve(buttonNumber: 0, isTablet: true, isEraserEnd: false) == nil)
    #expect(InputButton.resolve(buttonNumber: 0, isTablet: false, isEraserEnd: false) == nil)
  }

  @Test func eraserEndIsItsOwnButton() {
    #expect(InputButton.resolve(buttonNumber: 0, isTablet: true, isEraserEnd: true) == .eraserTip)
  }

  @Test func barrelButtonsAndMouseButtonsAreToldApart() {
    #expect(
      InputButton.resolve(buttonNumber: 1, isTablet: true, isEraserEnd: false) == .stylusButton1)
    #expect(
      InputButton.resolve(buttonNumber: 2, isTablet: true, isEraserEnd: false) == .stylusButton2)
    #expect(
      InputButton.resolve(buttonNumber: 1, isTablet: false, isEraserEnd: false) == .mouseRight)
    #expect(
      InputButton.resolve(buttonNumber: 2, isTablet: false, isEraserEnd: false) == .mouseMiddle)
    #expect(
      InputButton.resolve(buttonNumber: 3, isTablet: false, isEraserEnd: false) == .mouse4)
    #expect(
      InputButton.resolve(buttonNumber: 4, isTablet: false, isEraserEnd: false) == .mouse5)
  }

  @Test func eraserEndUsesTheSelectedEraserByDefault() {
    #expect(InputSettings().assignment(for: .eraserTip) == .selected)
    #expect(InputSettings().assignment(for: .stylusButton1) == .partialEraser)
  }

  @Test func everyButtonMapsToATool() {
    var settings = InputSettings()
    for button in InputButton.allCases {
      settings.setAssignment(.strokeEraser, for: button)
      #expect(settings.assignment(for: button) == .strokeEraser)
    }
  }

  @Test func assigningTheDefaultClearsTheOverride() {
    var settings = InputSettings()
    settings.setAssignment(.pen, for: .stylusButton1)
    #expect(settings.assignments.count == 1)
    settings.setAssignment(
      InputSettings.defaultAssignment(for: .stylusButton1), for: .stylusButton1)
    #expect(settings.assignments.isEmpty)
  }

  @Test func palmRestingWhilePenIsNearDoesNotDraw() {
    let settings = InputSettings()
    #expect(settings.rejects(isPointer: true, penIsNear: true))
    #expect(!settings.rejects(isPointer: false, penIsNear: true))
    #expect(!settings.rejects(isPointer: true, penIsNear: false))
  }

  @Test func palmRejectionCanBeTurnedOff() {
    let settings = InputSettings(palmRejection: false)
    #expect(!settings.rejects(isPointer: true, penIsNear: true))
  }

  @Test func settingsSurviveEncoding() throws {
    var settings = InputSettings(palmRejection: false)
    settings.setAssignment(.pen, for: .mouseRight)
    let decoded = try JSONDecoder().decode(
      InputSettings.self, from: JSONEncoder().encode(settings))
    #expect(decoded == settings)
  }

  @Test func ignoredLeadingEventsAreClampedAndSurviveACodableRoundTrip() throws {
    #expect(InputSettings(ignoredLeadingEvents: 99).ignoredLeadingEvents == 10)
    let saved = try JSONEncoder().encode(InputSettings(ignoredLeadingEvents: 3))
    #expect(try JSONDecoder().decode(InputSettings.self, from: saved).ignoredLeadingEvents == 3)
    // Settings saved before the field existed still load.
    let old = Data(#"{"palmRejection":false,"assignments":[]}"#.utf8)
    let decoded = try JSONDecoder().decode(InputSettings.self, from: old)
    #expect(!decoded.palmRejection && decoded.ignoredLeadingEvents == 0)
  }
}

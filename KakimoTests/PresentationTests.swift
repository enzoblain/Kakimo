import Testing

@testable import Kakimo

struct PresentationTests {
  @Test func clickerKeysMoveForwardAndBack() {
    // Page Down, Right, Space and Return advance; Page Up and Left go back.
    for code: UInt16 in [121, 124, 49, 36] { #expect(PresentationCommand.forKey(code) == .next) }
    for code: UInt16 in [116, 123] { #expect(PresentationCommand.forKey(code) == .previous) }
  }

  @Test func homeEndAndEscapeJumpOrExit() {
    #expect(PresentationCommand.forKey(115) == .first)
    #expect(PresentationCommand.forKey(119) == .last)
    #expect(PresentationCommand.forKey(53) == .exit)
  }

  @Test func otherKeysAreIgnored() {
    #expect(PresentationCommand.forKey(0) == nil)
  }
}

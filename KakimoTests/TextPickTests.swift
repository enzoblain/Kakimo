import Testing

@testable import Kakimo

struct TextPickTests {
  @Test func theSwitchAndOptionDecideTheSelectionType() {
    #expect(TextPick.takesRectangle(option: false, switchOn: true))
    #expect(!TextPick.takesRectangle(option: false, switchOn: false))
    #expect(TextPick.takesRectangle(option: true, switchOn: false))
    #expect(!TextPick.takesRectangle(option: true, switchOn: true))
  }
}

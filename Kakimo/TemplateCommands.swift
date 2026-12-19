import AppKit
import KakimoKit
import SwiftUI

/// The templates of the app, shared by every window and saved in Application Support.
@MainActor let pageTemplates = PageTemplateStore.standard()

/// What a window is opened for: a new document, from a template or the default setup. The
/// token makes each request a distinct window value, so every request opens a new window.
struct NewDocumentRequest: Codable, Hashable {
  var templateID: PageTemplate.ID?
  var token = UUID()
}

/// The Page menu's template commands: save the page setup, apply a template to the page, start
/// a document from one, choose the default for new pages and documents.
struct TemplateCommands: View {
  /// The focused window's page commands, `nil` when no document is focused.
  let actions: PageActions?
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    Menu("Templates") {
      Button("Save Page Setup as Template…") { save() }
        .disabled(actions == nil)
      if !pageTemplates.templates.isEmpty { Divider() }
      ForEach(pageTemplates.templates) { template in
        Menu(template.name) {
          Button("Apply to Page") { actions?.applyTemplate(template) }
            .disabled(actions == nil)
          Button("New Document from Template") {
            openWindow(value: NewDocumentRequest(templateID: template.id))
          }
          Toggle(
            "Use for New Pages and Documents",
            isOn: Binding(
              get: { pageTemplates.defaultID == template.id },
              set: { isOn in fail { try pageTemplates.setDefault(isOn ? template.id : nil) } }))
          Divider()
          Button("Delete Template") { fail { try pageTemplates.delete(template.id) } }
        }
      }
    }
  }

  /// Asks for a name and saves the current page's setup under it.
  private func save() {
    guard let actions else { return }
    let alert = NSAlert()
    alert.messageText = "Save Page Setup as Template"
    alert.informativeText = "New pages and documents can start from this size and paper."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
    field.stringValue = "Template \(pageTemplates.templates.count + 1)"
    alert.accessoryView = field
    alert.addButton(withTitle: "Save Template")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    fail { try pageTemplates.save(actions.makeTemplate(name)) }
  }

  /// Runs a change to the store and tells the user if it could not be saved.
  private func fail(_ change: () throws -> Void) {
    do { try change() } catch {
      NSAlert(error: error).runModal()
    }
  }
}

import AppKit

extension NSAlert {
  /// Shows the alert as a sheet attached to the focused window, as the HIG asks, or app-modal
  /// when no window is open.
  ///
  /// - Parameter completion: Called with the button the user clicked once the alert closes.
  func present(
    then completion: @escaping @MainActor (NSApplication.ModalResponse) -> Void = { _ in }
  ) {
    guard let window = NSApp.keyWindow ?? NSApp.mainWindow, window.attachedSheet == nil else {
      completion(runModal())
      return
    }
    beginSheetModal(for: window) { response in
      MainActor.assumeIsolated { completion(response) }
    }
  }
}

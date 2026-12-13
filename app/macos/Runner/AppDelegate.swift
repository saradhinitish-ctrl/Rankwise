import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // 14.4: closing the window keeps Rankwise running (no Dock change), so study reminders and
  // pings keep arriving. Quitting stops them until the app is opened again.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // Clicking the Dock icon brings the closed window back.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      for window in sender.windows where window is MainFlutterWindow {
        window.makeKeyAndOrderFront(self)
      }
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

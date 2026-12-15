import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // 14.4: closing the window keeps Rankwise running (no Dock change), so study reminders and
  // pings keep arriving. Quitting stops them until the app is opened again.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // Desk card on: Quit closes down to just the card instead (see DeskCard.closeToCard).
  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if Quit.allowed || !DeskCard.isOn || Quit.systemIsEnding() { return .terminateNow }
    DeskCard.closeToCard()
    return .terminateCancel
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { _ in
      Quit.allowed = true
    }
    // Left as just the card (or opened at login that way): no window, no Dock icon. Dart shows the card shortly.
    if DeskCard.startsCardOnly {
      NSApp.setActivationPolicy(.accessory)
      for w in NSApp.windows where w is MainFlutterWindow { w.orderOut(nil) }
      // Never stay invisible: if the card hasn't come up within 20 s, show the window as usual.
      DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
        if !DeskCard.isOn && DeskCard.startsCardOnly { DeskCard.wake() }
      }
    }
  }

  // Clicking the Dock icon (or opening Rankwise again from Finder) brings the closed window back.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if DeskCard.startsCardOnly {
      DeskCard.wake()
      return true
    }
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
